/* Generated from Sources/LuaMetadata/Libraries by Scripts/embed-arguments.py. Do not edit. */

static const luart_argument args0[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"services", "", ARG_LIST, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args1[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"services", "", ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args2[] = {
  {"device", "device", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"services", "", ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args3[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"signal", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"services", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args4[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args5[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args6[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING | ARG_NUMBER | ARG_TABLE, 0, -1, 1},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args7[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING | ARG_NUMBER | ARG_TABLE, 0, -1, 1},
  {"answer", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args8[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args9[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args10[] = {
  {"type", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args11[] = {
  {"type", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args12[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"type", "", ARG_STRING, 0, -1, 1},
  {"port", "", ARG_INTEGER, 0, -1, 2},
  {"details", "", ARG_TABLE, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args13[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"year", "", ARG_INTEGER, 0, 1, -1},
  {"month", "", ARG_STRING | ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"hour", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"min", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"sec", "", ARG_NUMBER, ARG_OPTIONAL, 1, -1},
  {"era", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"leap_month", "", ARG_BOOLEAN, ARG_OPTIONAL, 1, -1},
  {"to", "", ARG_STRING, 0, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args14[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"time", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args15[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"year", "", ARG_INTEGER, 0, 1, -1},
  {"month", "", ARG_STRING | ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"hour", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"min", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"sec", "", ARG_NUMBER, ARG_OPTIONAL, 1, -1},
  {"era", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"leap_month", "", ARG_BOOLEAN, ARG_OPTIONAL, 1, -1},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args16[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"month", "", ARG_STRING | ARG_INTEGER, 0, 1, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"leap_month", "", ARG_BOOLEAN, ARG_OPTIONAL, 1, -1},
  {"after", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args17[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"year", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args18[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"time", "", ARG_NUMBER, 0, -1, 1},
  {"years", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"months", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"weeks", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"days", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"hours", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"minutes", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args19[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"from", "", ARG_NUMBER, 0, -1, 1},
  {"to", "", ARG_NUMBER, 0, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args20[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"time", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"style", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args21[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"delay", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args22[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args23[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"sensitivity", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args24[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"sensitivity", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args25[] = {
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args26[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args27[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args28[] = {
  {"camera", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
  {"frames", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
  {"delay", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args29[] = {
  {"photos", "", ARG_LIST, 0, -1, 0},
  {"lights", "", ARG_LIST, 0, -1, 1},
  {"size", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 4},
  {"even_light", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args30[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"black", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"white", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args31[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"strength", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"flip_green", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args32[] = {
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 0},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args33[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args34[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args35[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args36[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args37[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args38[] = {
  {"camera", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"zoom", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"flash", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"torch", "", ARG_BOOLEAN | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"exposure", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"focus", "", ARG_STRING | ARG_NUMBER | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"shutter", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"iso", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"white_balance", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args39[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args40[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args41[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args42[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args43[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args44[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 2},
  {"key", "", ARG_STRING, 0, -1, 1},
  {"algorithm", "", ARG_STRING, 0, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args45[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args46[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"urlsafe", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args47[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args48[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args49[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args50[] = {
  {"count", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args51[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args52[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args53[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args54[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args55[] = {
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
  {"year", "", ARG_INTEGER, 0, 0, -1},
  {"month", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"hour", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"min", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"sec", "", ARG_NUMBER, ARG_OPTIONAL, 0, -1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args56[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"years", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"months", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"weeks", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"days", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"hours", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"minutes", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args57[] = {
  {"from", "", ARG_NUMBER, 0, -1, 1},
  {"to", "", ARG_NUMBER, 0, -1, 0},
  {"unit", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args58[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"unit", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args59[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args60[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args61[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args62[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args63[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args64[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args65[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args66[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args67[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"recursive", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args68[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args69[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args70[] = {
  {"...", "", ARG_STRING, ARG_VARIADIC, -1, 0},
};

static const luart_argument args71[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args72[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args73[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args74[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"fullscreen", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"frame_rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_draw", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_touch", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_key", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_resize", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args75[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args76[] = {
  {"color", "", ARG_COLOR, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args77[] = {
  {"from", "", ARG_POINT, 0, -1, 0},
  {"to", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args78[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args79[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args80[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args81[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args82[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args83[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radii", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args84[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args85[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args86[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args87[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
};

static const luart_argument args88[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 1},
  {"size", "", ARG_NUMBER, 0, -1, 0},
  {"style", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args89[] = {
  {"horizontal", "", ARG_STRING, 0, -1, 0},
  {"vertical", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args90[] = {
  {"red", "", ARG_NUMBER, 0, -1, 0},
  {"green", "", ARG_NUMBER, 0, -1, 1},
  {"blue", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args91[] = {
  {"hue", "", ARG_NUMBER, 0, -1, 0},
  {"saturation", "", ARG_NUMBER, 0, -1, 1},
  {"brightness", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args92[] = {
  {"color", "", ARG_COLOR, ARG_SUBJECT, -1, 0},
};

static const luart_argument args93[] = {
  {"line_width", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args94[] = {
  {"cap", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args95[] = {
  {"join", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args96[] = {
  {"...", "", ARG_NUMBER, ARG_OPTIONAL | ARG_VARIADIC, -1, 0},
};

static const luart_argument args97[] = {
  {"alpha", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args98[] = {
  {"mode", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args99[] = {
  {"smooth", "", ARG_BOOLEAN, ARG_SUBJECT, -1, 0},
};

static const luart_argument args100[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args101[] = {
  {"angle", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"around", "", ARG_POINT, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args102[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args103[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args104[] = {
  {"size", "", ARG_SIZE, 0, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args105[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args106[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args107[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args108[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"part", "", ARG_RECTANGLE, 0, -1, 1},
  {"at", "", ARG_POINT, 0, -1, 5},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 7},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 8},
};

static const luart_argument args109[] = {
  {"place", "", ARG_POINT | ARG_RECTANGLE, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
};

static const luart_argument args110[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args111[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args112[] = {
  {"format", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args113[] = {
  {"x", "", ARG_INTEGER, 0, -1, 0},
  {"y", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args114[] = {
  {"at", "", ARG_POINT, 0, -1, 0},
  {"color", "", ARG_COLOR, 0, -1, 2},
};

static const luart_argument args115[] = {
  {"change", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args116[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
  {"draw", "", ARG_FUNCTION, 0, -1, 2},
  {"pages", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args117[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args118[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"strength", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sharpness", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args119[] = {
  {"events", "", ARG_LIST, 0, -1, 0},
};

static const luart_argument args120[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args121[] = {
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args122[] = {
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args123[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args124[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args125[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args126[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args127[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args128[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING | ARG_TABLE, 0, -1, 1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args129[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"method", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"body", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"form", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args130[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args131[] = {
  {"value", "", ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args132[] = {
  {"value", "", ARG_ANY, 0, -1, 0},
  {"indent", "", ARG_INTEGER | ARG_STRING | ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args133[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args134[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args135[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args136[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args137[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"meters", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args138[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args139[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args140[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"bearing", "", ARG_NUMBER, 0, -1, 1},
  {"meters", "", ARG_NUMBER, 0, -1, 2},
};

static const luart_argument args141[] = {
  {"address", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args142[] = {
  {"position", "", ARG_POSITION, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args143[] = {
  {"address", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"username", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"password", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"will", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"client_id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"keep_alive", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args144[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 1},
  {"retain", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args145[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, 1},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args146[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args147[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args148[] = {
  {"tune", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"tracks", "", ARG_LIST, 0, 0, -1},
  {"instrument", "instrument", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"tempo", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"length", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"octave", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"transpose", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"start", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"loop", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args149[] = {
  {"tune", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"tracks", "", ARG_LIST, 0, 0, -1},
  {"path", "", ARG_STRING, 0, -1, 1},
  {"instrument", "instrument", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"tempo", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"length", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"octave", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"transpose", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"start", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args150[] = {
  {"tune", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"tracks", "", ARG_LIST, 0, 0, -1},
  {"instrument", "instrument", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"tempo", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"length", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"octave", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"transpose", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"start", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args151[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"octave", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args152[] = {
  {"root", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"octaves", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args153[] = {
  {"note", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args154[] = {
  {"number", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args155[] = {
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args156[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"recordings", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"loop", "", ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"release", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"program", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"bank", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args157[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args158[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_join", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args159[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args160[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args161[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args162[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args163[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args164[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"body", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"subtitle", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"delay", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"at", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"image", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"buttons", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"run", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args165[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args166[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args167[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args168[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args169[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args170[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args171[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args172[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"replacement", "", ARG_STRING | ARG_TABLE | ARG_FUNCTION, 0, -1, 2},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 7},
};

static const luart_argument args173[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"separator", "", ARG_STRING, 0, -1, 1},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args174[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args175[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args176[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args177[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING, 0, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args178[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args179[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args180[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args181[] = {
  {"from", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"to", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args182[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args183[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args184[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"save", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args185[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args186[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args187[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"input", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args188[] = {
  {"host", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"port", "", ARG_INTEGER, 0, -1, 1},
  {"tls", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args189[] = {
  {"data", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args190[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args191[] = {
  {"count", "", ARG_INTEGER, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args192[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args193[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_connect", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args194[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args195[] = {
  {"port", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args196[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"host", "", ARG_STRING, 0, -1, 1},
  {"port", "", ARG_INTEGER, 0, -1, 2},
};

static const luart_argument args197[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args198[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args199[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args200[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args201[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args202[] = {
  {"level", "", ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args203[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args204[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args205[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args206[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args207[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args208[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args209[] = {
  {"pitch", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"tone", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args210[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"voice", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"speed", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"pitch", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args211[] = {
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args212[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"readonly", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args213[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args214[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args215[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args216[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args217[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args218[] = {
  {"run", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args219[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"default", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args220[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_ANY, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args221[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"change", "", ARG_FUNCTION, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args222[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args223[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args224[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args225[] = {
  {"seconds", "", ARG_NUMBER, 0, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args226[] = {
  {"time", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args227[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args228[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args229[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args230[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args231[] = {
  {"source", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"sensitivity", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"count", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"side", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"fingers", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"accessory", "accessory", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"device", "device", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, -1},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args232[] = {
  {"source", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"data", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args233[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args234[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args235[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"locked", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"on_dismiss", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args236[] = {
  {"id", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args237[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"buttons", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args238[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"action", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args239[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"placeholder", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args240[] = {
  {"text", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"url", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"file", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"files", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"image", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args241[] = {
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args242[] = {
  {"types", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args243[] = {
  {"delay", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args244[] = {
  {"interval", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args245[] = {
  {"...", "widget", ARG_OBJECT, ARG_VARIADIC, -1, 0},
};

static const luart_argument args246[] = {
  {"widget", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"index", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args247[] = {
  {"widget", "widget", ARG_OBJECT | ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args248[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args249[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args250[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args251[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args252[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args253[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args254[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args255[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"count", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"side", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"fingers", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args256[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"count", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"side", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"fingers", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args257[] = {
  {"sight", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args258[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_request", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args259[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"protocols", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args260[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args261[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args262[] = {
  {"contents", "widget", ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"small", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"medium", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"large", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"tap", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args263[] = {
  {"entries", "", ARG_TABLE, 0, -1, 0},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args264[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"files", "", ARG_LIST, 0, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args265[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args266[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"file", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args267[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_function functions[] = {
  {"bluetooth.devices", args0, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"bluetooth.find", args1, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"bluetooth.connect", args2, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"bluetooth.watch", args3, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"device:connect", args4, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"device:read", args5, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"device:write", args6, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"device:ask", args7, 5, ARGS_NAMED, 1, 0, 3, 2},
  {"device:on_value", args8, 4, ARGS_NAMED, 1, 0, 4, -1},
  {"device:on_connection", args9, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"bonjour.services", args10, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"bonjour.watch", args11, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"bonjour.advertise", args12, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.convert", args13, 13, ARGS_NAMED, 0, 0, 5, -1},
  {"calendar.components", args14, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.make", args15, 12, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.next", args16, 8, ARGS_NAMED, 0, 0, 5, -1},
  {"calendar.months", args17, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.add", args18, 10, ARGS_NAMED, 0, 0, 3, 2},
  {"calendar.difference", args19, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.format", args20, 5, ARGS_NAMED, 0, 0, 5, -1},
  {"camera.take_photo", args21, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"camera.save_to_photos", args22, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.on", args23, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"camera.wait_for", args24, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"camera.brightness", args25, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.watch_brightness", args26, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"camera.graph_brightness", args27, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"camera.depth", args28, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"camera.relief", args29, 6, ARGS_NAMED, 0, 0, 6, -1},
  {"surface:save_height_map", args30, 5, ARGS_NAMED, 1, 1, 5, -1},
  {"surface:save_normal_map", args31, 5, ARGS_NAMED, 1, 1, 5, -1},
  {"surface:height_range", args32, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"surface:height_at", args33, 2, ARGS_LIST, 1, 1, 2, -1},
  {"surface:distance_at", args34, 2, ARGS_LIST, 1, 1, 2, -1},
  {"camera.record", args35, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"camera.start_recording", args36, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"camera.show", args37, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.set", args38, 9, ARGS_NAMED, 0, 0, 1, 0},
  {"clipboard.set", args39, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.md5", args40, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha1", args41, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha256", args42, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha512", args43, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.hmac", args44, 4, ARGS_NAMED, 0, 1, 4, -1},
  {"crypto.crc32", args45, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.base64_encode", args46, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.base64_decode", args47, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_encode", args48, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_decode", args49, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.random_bytes", args50, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"date.iso", args51, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.format", args52, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.parse", args53, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.components", args54, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.make", args55, 8, ARGS_NAMED, 0, 1, 2, -1},
  {"date.add", args56, 9, ARGS_NAMED, 0, 1, 3, 1},
  {"date.difference", args57, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.start_of", args58, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"files.read", args59, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.write", args60, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.append", args61, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.lines", args62, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.exists", args63, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.info", args64, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.list", args65, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.mkdir", args66, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.remove", args67, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.move", args68, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.copy", args69, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.join", args70, 1, ARGS_LIST, 0, 1, 1, -1},
  {"files.basename", args71, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.dirname", args72, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.extension", args73, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.show", args74, 8, ARGS_NAMED, 0, 0, 1, 0},
  {"graphics.is_key_down", args75, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"graphics.clear", args76, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.line", args77, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.polyline", args78, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.polygon", args79, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.rect", args80, 7, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.rounded_rect", args81, 8, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.circle", args82, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.ellipse", args83, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.arc", args84, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.sector", args85, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.text", args86, 3, ARGS_NAMED, 0, 1, 4, -1},
  {"graphics.text_size", args87, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_font", args88, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.set_text_align", args89, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.rgb", args90, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.hsb", args91, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.set_color", args92, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_width", args93, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_cap", args94, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_join", args95, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_dash", args96, 1, ARGS_LIST, 0, 1, 1, -1},
  {"graphics.set_alpha", args97, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_blend", args98, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_smoothing", args99, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.translate", args100, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.rotate", args101, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.scale", args102, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.clip", args103, 6, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.new_image", args104, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.load_image", args105, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.decode_image", args106, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.draw_image", args107, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.draw_image_part", args108, 5, ARGS_NAMED, 0, 1, 9, -1},
  {"graphics.from_fractions", args109, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"image:draw", args110, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"image:save", args111, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:encode", args112, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:pixel", args113, 2, ARGS_LIST, 1, 1, 2, -1},
  {"image:set_pixel", args114, 2, ARGS_NAMED, 1, 1, 3, -1},
  {"image:map_pixels", args115, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"graphics.save_pdf", args116, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"haptics.play", args117, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"haptics.vibrate", args118, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"haptics.pattern", args119, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.find", args120, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"homekit.accessories", args121, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"homekit.scenes", args122, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.run_scene", args123, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"accessory:get", args124, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:has", args125, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:on_change", args126, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"http.get", args127, 5, ARGS_NAMED, 0, 1, 2, 1},
  {"http.post", args128, 6, ARGS_NAMED, 0, 1, 3, 2},
  {"http.request", args129, 8, ARGS_NAMED, 0, 1, 2, 1},
  {"http.fingerprint", args130, 2, ARGS_NAMED, 0, 1, 2, 1},
  {"http.url_encode", args131, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.encode", args132, 2, ARGS_VALUE, 0, 1, 2, 1},
  {"json.decode", args133, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"json.array", args134, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.object", args135, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"location.current", args136, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.watch", args137, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.distance", args138, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.bearing", args139, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.destination", args140, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"location.find", args141, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.address", args142, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"mqtt.connect", args143, 9, ARGS_NAMED, 0, 0, 2, 1},
  {"client:publish", args144, 4, ARGS_NAMED, 1, 0, 4, -1},
  {"client:subscribe", args145, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"client:unsubscribe", args146, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"client:receive", args147, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"music.play", args148, 12, ARGS_NAMED, 0, 0, 2, 1},
  {"music.save", args149, 11, ARGS_NAMED, 0, 0, 3, 2},
  {"music.length", args150, 10, ARGS_NAMED, 0, 0, 2, 1},
  {"music.chord", args151, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"music.scale", args152, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"music.number", args153, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.name", args154, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.pitch", args155, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.instrument", args156, 8, ARGS_NAMED, 0, 0, 3, 2},
  {"music.instruments", args157, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"nearby.host", args158, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"nearby.join", args159, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"phone:send", args160, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"phone:ask", args161, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"host:send", args162, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"notifications.notify", args163, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.schedule", args164, 11, ARGS_NAMED, 0, 1, 1, 0},
  {"notifications.cancel", args165, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.cancel_all", args166, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"notifications.pending", args167, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"regex.find", args168, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.match", args169, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.test", args170, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gmatch", args171, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gsub", args172, 8, ARGS_NAMED, 0, 1, 8, -1},
  {"regex.split", args173, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.escape", args174, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"secrets.ask", args175, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.get", args176, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"secrets.set", args177, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.remove", args178, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.on", args179, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.wait_for", args180, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.steps", args181, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.read", args182, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.watch", args183, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sensors.record", args184, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"sensors.graph", args185, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.is_available", args186, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"shortcuts.run", args187, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"socket.connect", args188, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"connection:send", args189, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"connection:read_line", args190, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"connection:read", args191, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"connection:receive", args192, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.listen", args193, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"tcpserver:accept", args194, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.udp", args195, 2, ARGS_NAMED, 0, 0, 1, 0},
  {"udp:send", args196, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"udp:receive", args197, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"sound.on", args198, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.wait_for", args199, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.watch", args200, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.graph", args201, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.pitch", args202, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.watch_pitch", args203, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.classify", args204, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.watch_sounds", args205, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.record", args206, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.start_recording", args207, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.play", args208, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.beep", args209, 5, ARGS_NAMED, 0, 0, 3, 2},
  {"speech.say", args210, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"speech.voices", args211, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sqlite.open", args212, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"database:exec", args213, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:query", args214, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:rows", args215, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:first", args216, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:value", args217, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:transaction", args218, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"storage.get", args219, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.set", args220, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.update", args221, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.remove", args222, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"storage.keys", args223, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"storage.clear", args224, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"timers.start", args225, 6, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.at", args226, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.pending", args227, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"timers.cancel", args228, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"timers.cancel_all", args229, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.on", args230, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.use", args231, 20, ARGS_NAMED, 0, 0, 2, 1},
  {"trigger.fire", args232, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.show", args233, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.push", args234, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.sheet", args235, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.find", args236, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.alert", args237, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.confirm", args238, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.prompt", args239, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"ui.share", args240, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.photo_picker", args241, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.file_picker", args242, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.after", args243, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.every", args244, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"widget:add", args245, 1, ARGS_LIST, 1, 0, 1, -1},
  {"widget:insert", args246, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"widget:remove", args247, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widget:draw", args248, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"vision.text", args249, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.classify", args250, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.faces", args251, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.animals", args252, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.bodies", args253, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.hands", args254, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.on", args255, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.wait_for", args256, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.watch", args257, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"webserver.start", args258, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"websocket.connect", args259, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"websocket:send", args260, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"websocket:receive", args261, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widgets.show", args262, 8, ARGS_NAMED, 0, 0, 2, 1},
  {"widgets.timeline", args263, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"zip.create", args264, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"zip.list", args265, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"zip.read", args266, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"zip.extract", args267, 3, ARGS_NAMED, 0, 1, 3, -1},
};
