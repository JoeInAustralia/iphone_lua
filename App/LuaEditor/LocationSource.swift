import Contacts
import CoreLocation
import LuaRuntime
import UIKit

/// The phone's location, for the `location` library. Core Location wants to
/// be used on the main thread.
@MainActor
final class LocationController: NSObject {
    static let shared = LocationController()

    private let manager = CLLocationManager()
    private var handler: (@Sendable (LuaPosition) -> Void)?
    /// Why there is no position, if that is known.
    private(set) var problem: String?

    static let backgroundMessage = "iOS did not give the location to a script that runs in the background; pass it from "
        + "Shortcuts with Get Current Location, or use Run Lua Script on Screen"

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.pausesLocationUpdatesAutomatically = false
    }

    /// What the user has allowed, without asking.
    var permission: LuaPermissionStatus { LuaPermissionStatus(manager.authorizationStatus) }

    private var isInBackground: Bool { UIApplication.shared.applicationState == .background }

    /// Asks for access if need be, and waits for the user's answer.
    func authorize() async throws -> Bool {
        if manager.authorizationStatus == .notDetermined {
            // iOS asks only while the app is on screen.
            if isInBackground {
                throw LuaServiceError("this script needs the location: run it in the app once, to be asked for access", .unavailable)
            }
            manager.requestWhenInUseAuthorization()
            // Stopping the script cancels the sleep.
            while manager.authorizationStatus == .notDetermined { try await Task.sleep(for: .milliseconds(50)) }
        }
        return [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus)
    }

    func start(handler: @escaping @Sendable (LuaPosition) -> Void) {
        self.handler = handler
        problem = isInBackground ? Self.backgroundMessage : nil
        manager.startUpdatingLocation()
    }

    func stop() {
        handler = nil
        manager.stopUpdatingLocation()
    }
}

extension LocationController: CLLocationManagerDelegate {
    // Called on the thread that made the manager: the main one.
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            for location in locations where location.horizontalAccuracy >= 0 {
                handler?(LuaPosition(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                                     accuracy: location.horizontalAccuracy,
                                     altitude: location.verticalAccuracy > 0 ? location.altitude : nil,
                                     speed: location.speed >= 0 ? location.speed : nil,
                                     course: location.course >= 0 ? location.course : nil,
                                     date: location.timestamp))
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            // "Unknown" only means that it goes on trying.
            guard !isInBackground, (error as? CLError)?.code != .locationUnknown else { return }
            problem = "the location cannot be found: \(error.localizedDescription)"
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {}
}

/// `location` for scripts.
final class AppLocationSource: LuaLocationSource, @unchecked Sendable {
    static let shared = AppLocationSource()

    func authorize() async throws -> Bool { try await LocationController.shared.authorize() }

    func start(handler: @escaping @Sendable (LuaPosition) -> Void) {
        KeepAwake.set(.location, true)
        onMain { $0.start(handler: handler) }
    }

    func stop() {
        KeepAwake.set(.location, false)
        onMain { $0.stop() }
    }

    /// Asked for on the interpreter's thread, never on the main one.
    var problem: String? {
        DispatchQueue.main.sync { MainActor.assumeIsolated { LocationController.shared.problem } }
    }

    private func onMain(_ body: @escaping @MainActor (LocationController) -> Void) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { body(LocationController.shared) }
        }
    }

    // MARK: Addresses

    func place(at address: String) async throws -> LuaPlace? {
        try await Self.first { try await $0.geocodeAddressString(address) }
    }

    func address(latitude: Double, longitude: Double) async throws -> LuaPlace? {
        try await Self.first { try await $0.reverseGeocodeLocation(CLLocation(latitude: latitude, longitude: longitude)) }
    }

    private static func first(_ search: (CLGeocoder) async throws -> [CLPlacemark]) async throws -> LuaPlace? {
        do {
            // One geocoder does one search at a time.
            return try await search(CLGeocoder()).first.flatMap(place)
        } catch let error as CLError {
            switch error.code {
            case .geocodeFoundNoResult, .geocodeFoundPartialResult:
                return nil
            case .network:
                throw LuaServiceError("addresses cannot be looked up now: there is no internet connection, "
                                      + "or there were too many requests in a short time", .connectionFailed)
            default:
                throw LuaServiceError("addresses cannot be looked up now: \(error.localizedDescription)", .failed)
            }
        }
    }

    private static func place(_ mark: CLPlacemark) -> LuaPlace? {
        guard let coordinate = mark.location?.coordinate else { return nil }
        var parts: [String: String] = [:]
        parts["name"] = mark.name
        parts["street"] = mark.postalAddress.map(\.street).flatMap { $0.isEmpty ? nil : $0 }
            ?? [mark.subThoroughfare, mark.thoroughfare].compactMap { $0 }.nonEmpty?.joined(separator: " ")
        parts["suburb"] = mark.subLocality
        parts["city"] = mark.locality
        parts["state"] = mark.administrativeArea
        parts["postal_code"] = mark.postalCode
        parts["country"] = mark.country
        parts["country_code"] = mark.isoCountryCode
        parts["timezone"] = mark.timeZone?.identifier
        parts["address"] = mark.postalAddress.flatMap { address in
            CNPostalAddressFormatter.string(from: address, style: .mailingAddress)
                .split(separator: "\n").map(String.init).nonEmpty?.joined(separator: ", ")
        } ?? mark.name
        return LuaPlace(latitude: coordinate.latitude, longitude: coordinate.longitude, parts: parts)
    }
}

private extension Array {
    var nonEmpty: Self? { isEmpty ? nil : self }
}
