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
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args29[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args30[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args31[] = {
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

static const luart_argument args32[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args33[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args34[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args35[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args36[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args37[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 2},
  {"key", "", ARG_STRING, 0, -1, 1},
  {"algorithm", "", ARG_STRING, 0, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args38[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args39[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"urlsafe", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args40[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args41[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args42[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args43[] = {
  {"count", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args44[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args45[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args46[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args47[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args48[] = {
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
  {"year", "", ARG_INTEGER, 0, 0, -1},
  {"month", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"hour", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"min", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"sec", "", ARG_NUMBER, ARG_OPTIONAL, 0, -1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args49[] = {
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

static const luart_argument args50[] = {
  {"from", "", ARG_NUMBER, 0, -1, 1},
  {"to", "", ARG_NUMBER, 0, -1, 0},
  {"unit", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args51[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"unit", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args52[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args53[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args54[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args55[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args56[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args57[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args58[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args59[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args60[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"recursive", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args61[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args62[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args63[] = {
  {"...", "", ARG_STRING, ARG_VARIADIC, -1, 0},
};

static const luart_argument args64[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args65[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args66[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args67[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"fullscreen", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"frame_rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_draw", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_touch", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_key", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_resize", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args68[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args69[] = {
  {"color", "", ARG_COLOR, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args70[] = {
  {"from", "", ARG_POINT, 0, -1, 0},
  {"to", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args71[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args72[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args73[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args74[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args75[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args76[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radii", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args77[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args78[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args79[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args80[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
};

static const luart_argument args81[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 1},
  {"size", "", ARG_NUMBER, 0, -1, 0},
  {"style", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args82[] = {
  {"horizontal", "", ARG_STRING, 0, -1, 0},
  {"vertical", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args83[] = {
  {"red", "", ARG_NUMBER, 0, -1, 0},
  {"green", "", ARG_NUMBER, 0, -1, 1},
  {"blue", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args84[] = {
  {"hue", "", ARG_NUMBER, 0, -1, 0},
  {"saturation", "", ARG_NUMBER, 0, -1, 1},
  {"brightness", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args85[] = {
  {"color", "", ARG_COLOR, ARG_SUBJECT, -1, 0},
};

static const luart_argument args86[] = {
  {"line_width", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args87[] = {
  {"cap", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args88[] = {
  {"join", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args89[] = {
  {"...", "", ARG_NUMBER, ARG_OPTIONAL | ARG_VARIADIC, -1, 0},
};

static const luart_argument args90[] = {
  {"alpha", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args91[] = {
  {"mode", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args92[] = {
  {"smooth", "", ARG_BOOLEAN, ARG_SUBJECT, -1, 0},
};

static const luart_argument args93[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args94[] = {
  {"angle", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"around", "", ARG_POINT, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args95[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args96[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args97[] = {
  {"size", "", ARG_SIZE, 0, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args98[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args99[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args100[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args101[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"part", "", ARG_RECTANGLE, 0, -1, 1},
  {"at", "", ARG_POINT, 0, -1, 5},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 7},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 8},
};

static const luart_argument args102[] = {
  {"place", "", ARG_POINT | ARG_RECTANGLE, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
};

static const luart_argument args103[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args104[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args105[] = {
  {"format", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args106[] = {
  {"x", "", ARG_INTEGER, 0, -1, 0},
  {"y", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args107[] = {
  {"at", "", ARG_POINT, 0, -1, 0},
  {"color", "", ARG_COLOR, 0, -1, 2},
};

static const luart_argument args108[] = {
  {"change", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args109[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
  {"draw", "", ARG_FUNCTION, 0, -1, 2},
  {"pages", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args110[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args111[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"strength", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sharpness", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args112[] = {
  {"events", "", ARG_LIST, 0, -1, 0},
};

static const luart_argument args113[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args114[] = {
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args115[] = {
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args116[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args117[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args118[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args119[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args120[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args121[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING | ARG_TABLE, 0, -1, 1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args122[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"method", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"body", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"form", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args123[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args124[] = {
  {"value", "", ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args125[] = {
  {"value", "", ARG_ANY, 0, -1, 0},
  {"indent", "", ARG_INTEGER | ARG_STRING | ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args126[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args127[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args128[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args129[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args130[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"meters", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args131[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args132[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args133[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"bearing", "", ARG_NUMBER, 0, -1, 1},
  {"meters", "", ARG_NUMBER, 0, -1, 2},
};

static const luart_argument args134[] = {
  {"address", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args135[] = {
  {"position", "", ARG_POSITION, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args136[] = {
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

static const luart_argument args137[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 1},
  {"retain", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args138[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, 1},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args139[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args140[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args141[] = {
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

static const luart_argument args142[] = {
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

static const luart_argument args143[] = {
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

static const luart_argument args144[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"octave", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args145[] = {
  {"root", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"octaves", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args146[] = {
  {"note", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args147[] = {
  {"number", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args148[] = {
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args149[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"recordings", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"loop", "", ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"release", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"program", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"bank", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args150[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args151[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_join", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args152[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args153[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args154[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args155[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args156[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args157[] = {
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

static const luart_argument args158[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args159[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args160[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args161[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args162[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args163[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args164[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args165[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"replacement", "", ARG_STRING | ARG_TABLE | ARG_FUNCTION, 0, -1, 2},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 7},
};

static const luart_argument args166[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"separator", "", ARG_STRING, 0, -1, 1},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args167[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args168[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args169[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args170[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING, 0, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args171[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args172[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args173[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args174[] = {
  {"from", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"to", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args175[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args176[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args177[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"save", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args178[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args179[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args180[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"input", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args181[] = {
  {"host", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"port", "", ARG_INTEGER, 0, -1, 1},
  {"tls", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args182[] = {
  {"data", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args183[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args184[] = {
  {"count", "", ARG_INTEGER, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args185[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args186[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_connect", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args187[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args188[] = {
  {"port", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args189[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"host", "", ARG_STRING, 0, -1, 1},
  {"port", "", ARG_INTEGER, 0, -1, 2},
};

static const luart_argument args190[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args191[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args192[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args193[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args194[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args195[] = {
  {"level", "", ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args196[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args197[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args198[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args199[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args200[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args201[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args202[] = {
  {"pitch", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"tone", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args203[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"voice", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"speed", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"pitch", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args204[] = {
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args205[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"readonly", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args206[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args207[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args208[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args209[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args210[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args211[] = {
  {"run", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args212[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"default", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args213[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_ANY, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args214[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"change", "", ARG_FUNCTION, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args215[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args216[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args217[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args218[] = {
  {"seconds", "", ARG_NUMBER, 0, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args219[] = {
  {"time", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args220[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args221[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args222[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args223[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args224[] = {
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

static const luart_argument args225[] = {
  {"source", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"data", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args226[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args227[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args228[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"locked", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"on_dismiss", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args229[] = {
  {"id", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args230[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"buttons", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args231[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"action", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args232[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"placeholder", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args233[] = {
  {"text", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"url", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"file", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"files", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"image", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args234[] = {
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args235[] = {
  {"types", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args236[] = {
  {"delay", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args237[] = {
  {"interval", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args238[] = {
  {"...", "widget", ARG_OBJECT, ARG_VARIADIC, -1, 0},
};

static const luart_argument args239[] = {
  {"widget", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"index", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args240[] = {
  {"widget", "widget", ARG_OBJECT | ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args241[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args242[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args243[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args244[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args245[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args246[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args247[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args248[] = {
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

static const luart_argument args249[] = {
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

static const luart_argument args250[] = {
  {"sight", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args251[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_request", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args252[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"protocols", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args253[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args254[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args255[] = {
  {"contents", "widget", ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"small", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"medium", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"large", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"tap", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args256[] = {
  {"entries", "", ARG_TABLE, 0, -1, 0},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args257[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"files", "", ARG_LIST, 0, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args258[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args259[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"file", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args260[] = {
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
  {"camera.record", args28, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"camera.start_recording", args29, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"camera.show", args30, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.set", args31, 9, ARGS_NAMED, 0, 0, 1, 0},
  {"clipboard.set", args32, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.md5", args33, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha1", args34, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha256", args35, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha512", args36, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.hmac", args37, 4, ARGS_NAMED, 0, 1, 4, -1},
  {"crypto.crc32", args38, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.base64_encode", args39, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.base64_decode", args40, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_encode", args41, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_decode", args42, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.random_bytes", args43, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"date.iso", args44, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.format", args45, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.parse", args46, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.components", args47, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.make", args48, 8, ARGS_NAMED, 0, 1, 2, -1},
  {"date.add", args49, 9, ARGS_NAMED, 0, 1, 3, 1},
  {"date.difference", args50, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.start_of", args51, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"files.read", args52, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.write", args53, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.append", args54, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.lines", args55, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.exists", args56, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.info", args57, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.list", args58, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.mkdir", args59, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.remove", args60, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.move", args61, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.copy", args62, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.join", args63, 1, ARGS_LIST, 0, 1, 1, -1},
  {"files.basename", args64, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.dirname", args65, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.extension", args66, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.show", args67, 8, ARGS_NAMED, 0, 0, 1, 0},
  {"graphics.is_key_down", args68, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"graphics.clear", args69, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.line", args70, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.polyline", args71, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.polygon", args72, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.rect", args73, 7, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.rounded_rect", args74, 8, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.circle", args75, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.ellipse", args76, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.arc", args77, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.sector", args78, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.text", args79, 3, ARGS_NAMED, 0, 1, 4, -1},
  {"graphics.text_size", args80, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_font", args81, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.set_text_align", args82, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.rgb", args83, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.hsb", args84, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.set_color", args85, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_width", args86, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_cap", args87, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_join", args88, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_dash", args89, 1, ARGS_LIST, 0, 1, 1, -1},
  {"graphics.set_alpha", args90, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_blend", args91, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_smoothing", args92, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.translate", args93, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.rotate", args94, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.scale", args95, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.clip", args96, 6, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.new_image", args97, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.load_image", args98, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.decode_image", args99, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.draw_image", args100, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.draw_image_part", args101, 5, ARGS_NAMED, 0, 1, 9, -1},
  {"graphics.from_fractions", args102, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"image:draw", args103, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"image:save", args104, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:encode", args105, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:pixel", args106, 2, ARGS_LIST, 1, 1, 2, -1},
  {"image:set_pixel", args107, 2, ARGS_NAMED, 1, 1, 3, -1},
  {"image:map_pixels", args108, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"graphics.save_pdf", args109, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"haptics.play", args110, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"haptics.vibrate", args111, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"haptics.pattern", args112, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.find", args113, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"homekit.accessories", args114, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"homekit.scenes", args115, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.run_scene", args116, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"accessory:get", args117, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:has", args118, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:on_change", args119, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"http.get", args120, 5, ARGS_NAMED, 0, 1, 2, 1},
  {"http.post", args121, 6, ARGS_NAMED, 0, 1, 3, 2},
  {"http.request", args122, 8, ARGS_NAMED, 0, 1, 2, 1},
  {"http.fingerprint", args123, 2, ARGS_NAMED, 0, 1, 2, 1},
  {"http.url_encode", args124, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.encode", args125, 2, ARGS_VALUE, 0, 1, 2, 1},
  {"json.decode", args126, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"json.array", args127, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.object", args128, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"location.current", args129, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.watch", args130, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.distance", args131, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.bearing", args132, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.destination", args133, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"location.find", args134, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.address", args135, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"mqtt.connect", args136, 9, ARGS_NAMED, 0, 0, 2, 1},
  {"client:publish", args137, 4, ARGS_NAMED, 1, 0, 4, -1},
  {"client:subscribe", args138, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"client:unsubscribe", args139, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"client:receive", args140, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"music.play", args141, 12, ARGS_NAMED, 0, 0, 2, 1},
  {"music.save", args142, 11, ARGS_NAMED, 0, 0, 3, 2},
  {"music.length", args143, 10, ARGS_NAMED, 0, 0, 2, 1},
  {"music.chord", args144, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"music.scale", args145, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"music.number", args146, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.name", args147, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.pitch", args148, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.instrument", args149, 8, ARGS_NAMED, 0, 0, 3, 2},
  {"music.instruments", args150, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"nearby.host", args151, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"nearby.join", args152, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"phone:send", args153, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"phone:ask", args154, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"host:send", args155, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"notifications.notify", args156, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.schedule", args157, 11, ARGS_NAMED, 0, 1, 1, 0},
  {"notifications.cancel", args158, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.cancel_all", args159, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"notifications.pending", args160, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"regex.find", args161, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.match", args162, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.test", args163, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gmatch", args164, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gsub", args165, 8, ARGS_NAMED, 0, 1, 8, -1},
  {"regex.split", args166, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.escape", args167, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"secrets.ask", args168, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.get", args169, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"secrets.set", args170, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.remove", args171, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.on", args172, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.wait_for", args173, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.steps", args174, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.read", args175, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.watch", args176, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sensors.record", args177, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"sensors.graph", args178, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.is_available", args179, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"shortcuts.run", args180, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"socket.connect", args181, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"connection:send", args182, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"connection:read_line", args183, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"connection:read", args184, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"connection:receive", args185, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.listen", args186, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"tcpserver:accept", args187, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.udp", args188, 2, ARGS_NAMED, 0, 0, 1, 0},
  {"udp:send", args189, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"udp:receive", args190, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"sound.on", args191, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.wait_for", args192, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.watch", args193, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.graph", args194, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.pitch", args195, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.watch_pitch", args196, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.classify", args197, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.watch_sounds", args198, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.record", args199, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.start_recording", args200, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.play", args201, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.beep", args202, 5, ARGS_NAMED, 0, 0, 3, 2},
  {"speech.say", args203, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"speech.voices", args204, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sqlite.open", args205, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"database:exec", args206, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:query", args207, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:rows", args208, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:first", args209, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:value", args210, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:transaction", args211, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"storage.get", args212, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.set", args213, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.update", args214, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.remove", args215, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"storage.keys", args216, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"storage.clear", args217, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"timers.start", args218, 6, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.at", args219, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.pending", args220, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"timers.cancel", args221, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"timers.cancel_all", args222, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.on", args223, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.use", args224, 20, ARGS_NAMED, 0, 0, 2, 1},
  {"trigger.fire", args225, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.show", args226, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.push", args227, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.sheet", args228, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.find", args229, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.alert", args230, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.confirm", args231, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.prompt", args232, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"ui.share", args233, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.photo_picker", args234, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.file_picker", args235, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.after", args236, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.every", args237, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"widget:add", args238, 1, ARGS_LIST, 1, 0, 1, -1},
  {"widget:insert", args239, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"widget:remove", args240, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widget:draw", args241, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"vision.text", args242, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.classify", args243, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.faces", args244, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.animals", args245, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.bodies", args246, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.hands", args247, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.on", args248, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.wait_for", args249, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.watch", args250, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"webserver.start", args251, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"websocket.connect", args252, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"websocket:send", args253, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"websocket:receive", args254, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widgets.show", args255, 8, ARGS_NAMED, 0, 0, 2, 1},
  {"widgets.timeline", args256, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"zip.create", args257, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"zip.list", args258, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"zip.read", args259, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"zip.extract", args260, 3, ARGS_NAMED, 0, 1, 3, -1},
};
