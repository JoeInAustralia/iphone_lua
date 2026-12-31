import Foundation
import XCTest
import LuaRuntime

final class SQLiteLibraryTests: XCTestCase {
    private var home: TemporaryDirectory!
    private var readOnly: TemporaryDirectory!
    private var lua: LuaInterpreter!

    override func setUpWithError() throws {
        home = try TemporaryDirectory()
        readOnly = try TemporaryDirectory()
        lua = try interpreter()
    }

    private func interpreter(timeLimit: TimeInterval? = nil) throws -> LuaInterpreter {
        try LuaInterpreter(configuration: LuaConfiguration(timeLimit: timeLimit, fileAccess: [
            LuaFileAccess(home.url), LuaFileAccess(readOnly.url, writable: false),
        ]))
    }

    private func run(_ code: String) throws -> [LuaValue] {
        try lua.execute(code)
    }

    private func message(_ code: String) -> String? {
        do {
            _ = try lua.execute(code)
            return nil
        } catch {
            return (error as? LuaError)?.message
        }
    }

    func testCreateInsertAndQuery() throws {
        XCTAssertEqual(try run("""
            db = sqlite.open()
            db:exec([[
              create table people (id integer primary key, name text, age integer, height real);
              insert into people (name, age, height) values ('Ada', 36, 1.65);
              insert into people (name, age, height) values ('Grace', 85, 1.70);
            ]])
            local rows = db:query('select * from people order by id')
            return #rows, rows[1].name, rows[1].age, math.type(rows[1].age), rows[2].height, rows[2].id
            """), [2, "Ada", 36, "integer", 1.7, 2])
    }

    func testParameters() throws {
        XCTAssertEqual(try run("""
            local db = sqlite.open()
            db:exec('create table t (a, b)')
            db:exec({'insert into t values (?, ?)', values = {1, 'one'}})
            db:exec({'insert into t values (?, ?)', values = {2, 'two'}})
            db:exec({'insert into t values (:a, $b)', values = {a = 3, b = 'three'}})
            db:exec({'insert into t values (?2, ?1)', values = {'four', 4}})
            local names = {}
            for row in db:rows({'select b from t where a >= ? order by a', values = {2}}) do names[#names + 1] = row.b end
            return table.concat(names, ',')
            """), ["two,three,four"])
    }

    func testValueTypes() throws {
        XCTAssertEqual(try run("""
            local db = sqlite.open()
            db:exec('create table t (v)')
            for _, v in ipairs{1, 2.5, 'text', true, '\\0\\255'} do db:exec({'insert into t values (?)', values = {v}}) end
            assert(select(2, pcall(db.exec, db, {'insert into t values (?)', values = {nil}})):find('for NULL, give json.null'))
            db:exec({'insert into t values (?1 + ?2)', values = {nil, 1}})
            db:exec({'insert into t values (?)', values = {json.null}})
            local rows = db:query('select v, typeof(v) as t from t order by rowid')
            local out = {}
            for i, r in ipairs(rows) do out[#out + 1] = r.t .. '=' .. (i == 5 and #r.v or tostring(r.v)) end
            return table.concat(out, ' '), rows[5].v == '\\0\\255', rows[6].v
            """), ["integer=1 real=2.5 text=text integer=1 blob=2 null=nil null=nil", true, nil])
    }

    func testFirstValueAndChanges() throws {
        XCTAssertEqual(try run("""
            local db = sqlite.open()
            db:exec('create table t (n integer)')
            local inserted = db:exec('insert into t values (1), (2), (3)')
            local id = db:last_insert_id()
            local changed = db:exec({'update t set n = n * 10 where n > ?', values = {1}})
            return inserted, id, changed, db:value('select sum(n) from t'), db:first('select n from t order by n').n,
                   db:first('select n from t where n > 100'), db:value('select n from t where n > 100')
            """), [3, 3, 2, 51, 1, nil, nil])
    }

    func testRowsLoopCanStopEarly() throws {
        XCTAssertEqual(try run("""
            local db = sqlite.open()
            db:exec('create table t (n)')
            for i = 1, 10 do db:exec({'insert into t values (?)', values = {i}}) end
            local seen = 0
            for row in db:rows('select n from t order by n') do
              seen = seen + 1
              if row.n == 3 then break end
            end
            db:exec('drop table t')  -- would fail if the loop's statement were still open
            return seen
            """), [3])
    }

    func testTransactions() throws {
        XCTAssertEqual(try run("""
            local db = sqlite.open()
            db:exec('create table t (n)')
            local result = db:transaction(function(d)
              d:exec({'insert into t values (?)', values = {7}})
              return 'done', 7
            end)
            local ok, err = pcall(db.transaction, db, function(d)
              d:exec('insert into t values (8)')
              error('give up')
            end)
            db:transaction(function(d)
              d:exec('insert into t values (9)')
              pcall(d.transaction, d, function(inner)
                inner:exec('insert into t values (10)')
                error('inner only')
              end)
            end)
            local list = {}
            for row in db:rows('select n from t order by n') do list[#list + 1] = row.n end
            return result, ok, err:match('give up') ~= nil, table.concat(list, ',')
            """), ["done", false, true, "7,9"])
    }

    func testFilesInPermittedDirectories() throws {
        try FileManager.default.createDirectory(at: home.url.appendingPathComponent("data"),
                                                withIntermediateDirectories: true)
        _ = try run("""
            local db = assert(sqlite.open('data/app.db'))
            db:exec('create table notes (text)')
            db:exec({'insert into notes values (?)', values = {'saved'}})
            db:close()
            """)
        XCTAssertTrue(FileManager.default.fileExists(atPath: home.url.appendingPathComponent("data/app.db").path))
        let other = try interpreter()
        XCTAssertEqual(try other.execute("""
            local db <close> = sqlite.open('data/app.db')
            return db:value('select text from notes')
            """), ["saved"])
    }

    func testOpenFailures() throws {
        let outside = try TemporaryDirectory()
        let path = outside.url.appendingPathComponent("x.db").path
        XCTAssertEqual(try run("return sqlite.open('\(path)')"),
                       [nil, .string("\(path): outside the permitted directories"), "permission_denied"])
        XCTAssertEqual(try run("return sqlite.open('missing/dir/x.db')")[0], .nil)
        let readOnlyPath = readOnly.url.appendingPathComponent("r.db").path
        XCTAssertEqual(try run("return sqlite.open('\(readOnlyPath)')"),
                       [nil, .string("\(readOnlyPath): the directory is read-only"), "permission_denied"])
        // An existing database in a read-only directory opens read-only.
        let setup = try LuaInterpreter(configuration: LuaConfiguration(fileAccess: [LuaFileAccess(readOnly.url)]))
        try setup.execute("local db = sqlite.open('r.db') db:exec('create table t (n)') db:close()")
        XCTAssertEqual(try run("""
            local db = assert(sqlite.open({'\(readOnlyPath)', readonly = true}))
            local ok, err = pcall(db.exec, db, 'insert into t values (1)')
            return db:value('select count(*) from t'), ok, err:match('readonly') ~= nil
            """), [0, false, true])
        let noFiles = try LuaInterpreter()
        XCTAssertEqual(try noFiles.execute("return sqlite.open('a.db')"),
                       [nil, "a.db: file access is not available (no permitted directories)", "permission_denied"])
        XCTAssertEqual(try noFiles.execute("return sqlite.open(':memory:') ~= nil"), [true])
    }

    func testAttachIsRefused() throws {
        let outside = try TemporaryDirectory()
        let message = self.message("""
            local db = sqlite.open()
            db:exec("attach database '\(outside.url.appendingPathComponent("x.db").path)' as other")
            """)
        XCTAssertNotNil(message)
        XCTAssertFalse(FileManager.default.fileExists(atPath: outside.url.appendingPathComponent("x.db").path))
    }

    func testErrors() throws {
        XCTAssertTrue(message("sqlite.open():exec('selec 1')")?.contains("syntax error") == true)
        XCTAssertTrue(message("sqlite.open():query({'select ?, ?', values = {1}})")?
            .contains("the statement has 2 parameters, but 1 value was given") == true)
        XCTAssertTrue(message("sqlite.open():query('select 1; select 2')")?.contains("only one statement") == true)
        XCTAssertTrue(message("sqlite.open():exec({'select ?', values = {print}})")?.contains("cannot store a function") == true)
        XCTAssertTrue(message("local db = sqlite.open() db:close() db:exec('select 1')")?
            .contains("the database is closed") == true)
        XCTAssertEqual(try run("local db = sqlite.open() local s = tostring(db) db:close() return s, tostring(db)"),
                       ["database (:memory:)", "database (closed)"])
        XCTAssertEqual(try run("return type(sqlite.version)"), ["string"])
    }

    func testLongQueryStopsAtTimeLimit() throws {
        let lua = try interpreter(timeLimit: 0.3)
        let start = Date()
        XCTAssertThrowsError(try lua.execute("""
            local db = sqlite.open()
            return db:value('with recursive c(x) as (select 1 union all select x + 1 from c) select count(*) from c')
            """)) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .timeLimit)
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
        // The interpreter carries on afterwards.
        XCTAssertEqual(try lua.execute("return sqlite.open():value('select 1 + 1')"), [2])
    }

    func testCancellingALongQuery() throws {
        let lua = try interpreter()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { lua.cancel() }
        XCTAssertThrowsError(try lua.execute("""
            local db = sqlite.open()
            return db:value('with recursive c(x) as (select 1 union all select x + 1 from c) select count(*) from c')
            """)) { error in
            XCTAssertEqual((error as? LuaError)?.kind, .cancelled)
        }
    }
}
