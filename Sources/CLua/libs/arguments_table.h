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
};

static const luart_argument args24[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"sensitivity", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args25[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args26[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args27[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args28[] = {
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

static const luart_argument args29[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args30[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args31[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args32[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args33[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args34[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 2},
  {"key", "", ARG_STRING, 0, -1, 1},
  {"algorithm", "", ARG_STRING, 0, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args35[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args36[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"urlsafe", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args37[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args38[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args39[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args40[] = {
  {"count", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args41[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args42[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args43[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args44[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args45[] = {
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
  {"year", "", ARG_INTEGER, 0, 0, -1},
  {"month", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"hour", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"min", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"sec", "", ARG_NUMBER, ARG_OPTIONAL, 0, -1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args46[] = {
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

static const luart_argument args47[] = {
  {"from", "", ARG_NUMBER, 0, -1, 1},
  {"to", "", ARG_NUMBER, 0, -1, 0},
  {"unit", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args48[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"unit", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args49[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args50[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args51[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args52[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args53[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args54[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args55[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args56[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args57[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"recursive", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args58[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args59[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args60[] = {
  {"...", "", ARG_STRING, ARG_VARIADIC, -1, 0},
};

static const luart_argument args61[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args62[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args63[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args64[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"fullscreen", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"frame_rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_draw", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_touch", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_key", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_resize", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args65[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args66[] = {
  {"color", "", ARG_COLOR, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args67[] = {
  {"from", "", ARG_POINT, 0, -1, 0},
  {"to", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args68[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args69[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args70[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args71[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args72[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args73[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radii", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args74[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args75[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args76[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args77[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
};

static const luart_argument args78[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 1},
  {"size", "", ARG_NUMBER, 0, -1, 0},
  {"style", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args79[] = {
  {"horizontal", "", ARG_STRING, 0, -1, 0},
  {"vertical", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args80[] = {
  {"red", "", ARG_NUMBER, 0, -1, 0},
  {"green", "", ARG_NUMBER, 0, -1, 1},
  {"blue", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args81[] = {
  {"hue", "", ARG_NUMBER, 0, -1, 0},
  {"saturation", "", ARG_NUMBER, 0, -1, 1},
  {"brightness", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args82[] = {
  {"color", "", ARG_COLOR, ARG_SUBJECT, -1, 0},
};

static const luart_argument args83[] = {
  {"line_width", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args84[] = {
  {"cap", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args85[] = {
  {"join", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args86[] = {
  {"...", "", ARG_NUMBER, ARG_OPTIONAL | ARG_VARIADIC, -1, 0},
};

static const luart_argument args87[] = {
  {"alpha", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args88[] = {
  {"mode", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args89[] = {
  {"smooth", "", ARG_BOOLEAN, ARG_SUBJECT, -1, 0},
};

static const luart_argument args90[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args91[] = {
  {"angle", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"around", "", ARG_POINT, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args92[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args93[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args94[] = {
  {"size", "", ARG_SIZE, 0, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args95[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args96[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args97[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args98[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"part", "", ARG_RECTANGLE, 0, -1, 1},
  {"at", "", ARG_POINT, 0, -1, 5},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 7},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 8},
};

static const luart_argument args99[] = {
  {"place", "", ARG_POINT | ARG_RECTANGLE, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
};

static const luart_argument args100[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args101[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args102[] = {
  {"format", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args103[] = {
  {"x", "", ARG_INTEGER, 0, -1, 0},
  {"y", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args104[] = {
  {"at", "", ARG_POINT, 0, -1, 0},
  {"color", "", ARG_COLOR, 0, -1, 2},
};

static const luart_argument args105[] = {
  {"change", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args106[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
  {"draw", "", ARG_FUNCTION, 0, -1, 2},
  {"pages", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args107[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args108[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"strength", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sharpness", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args109[] = {
  {"events", "", ARG_LIST, 0, -1, 0},
};

static const luart_argument args110[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args111[] = {
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args112[] = {
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args113[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args114[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args115[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args116[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args117[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args118[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING | ARG_TABLE, 0, -1, 1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args119[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"method", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"body", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"form", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args120[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args121[] = {
  {"value", "", ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args122[] = {
  {"value", "", ARG_ANY, 0, -1, 0},
  {"indent", "", ARG_INTEGER | ARG_STRING | ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args123[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args124[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args125[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args126[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args127[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"meters", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args128[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args129[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args130[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"bearing", "", ARG_NUMBER, 0, -1, 1},
  {"meters", "", ARG_NUMBER, 0, -1, 2},
};

static const luart_argument args131[] = {
  {"address", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args132[] = {
  {"position", "", ARG_POSITION, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args133[] = {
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

static const luart_argument args134[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 1},
  {"retain", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args135[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, 1},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args136[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args137[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args138[] = {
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

static const luart_argument args139[] = {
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

static const luart_argument args140[] = {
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

static const luart_argument args141[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"octave", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args142[] = {
  {"root", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"octaves", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args143[] = {
  {"note", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args144[] = {
  {"number", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args145[] = {
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args146[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"recordings", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"loop", "", ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"release", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"program", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"bank", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args147[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args148[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_join", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args149[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args150[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args151[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args152[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args153[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args154[] = {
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
};

static const luart_argument args155[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args156[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args157[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args158[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args159[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args160[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"replacement", "", ARG_STRING | ARG_TABLE | ARG_FUNCTION, 0, -1, 2},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 7},
};

static const luart_argument args161[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"separator", "", ARG_STRING, 0, -1, 1},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args162[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args163[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args164[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args165[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING, 0, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args166[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args167[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args168[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args169[] = {
  {"from", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"to", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args170[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args171[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args172[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"save", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args173[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args174[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args175[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"input", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args176[] = {
  {"host", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"port", "", ARG_INTEGER, 0, -1, 1},
  {"tls", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args177[] = {
  {"data", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args178[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args179[] = {
  {"count", "", ARG_INTEGER, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args180[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args181[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_connect", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args182[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args183[] = {
  {"port", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args184[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"host", "", ARG_STRING, 0, -1, 1},
  {"port", "", ARG_INTEGER, 0, -1, 2},
};

static const luart_argument args185[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args186[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args187[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args188[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args189[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args190[] = {
  {"level", "", ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args191[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args192[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args193[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args194[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args195[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args196[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args197[] = {
  {"pitch", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"tone", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args198[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"voice", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"speed", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"pitch", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args199[] = {
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args200[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"readonly", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args201[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args202[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args203[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args204[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args205[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args206[] = {
  {"run", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args207[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"default", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args208[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_ANY, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args209[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"change", "", ARG_FUNCTION, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args210[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args211[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args212[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args213[] = {
  {"seconds", "", ARG_NUMBER, 0, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args214[] = {
  {"time", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args215[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args216[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args217[] = {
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

static const luart_argument args218[] = {
  {"source", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"data", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args219[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args220[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args221[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"locked", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"on_dismiss", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args222[] = {
  {"id", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args223[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"buttons", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args224[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"action", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args225[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"placeholder", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args226[] = {
  {"text", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"url", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"file", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"files", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"image", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args227[] = {
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args228[] = {
  {"types", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args229[] = {
  {"delay", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args230[] = {
  {"interval", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args231[] = {
  {"...", "widget", ARG_OBJECT, ARG_VARIADIC, -1, 0},
};

static const luart_argument args232[] = {
  {"widget", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"index", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args233[] = {
  {"widget", "widget", ARG_OBJECT | ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args234[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args235[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args236[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args237[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args238[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args239[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args240[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args241[] = {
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

static const luart_argument args242[] = {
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

static const luart_argument args243[] = {
  {"sight", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args244[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_request", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args245[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"protocols", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args246[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args247[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args248[] = {
  {"contents", "widget", ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"small", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"medium", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"large", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"tap", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args249[] = {
  {"entries", "", ARG_TABLE, 0, -1, 0},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args250[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"files", "", ARG_LIST, 0, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args251[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args252[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"file", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args253[] = {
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
  {"camera.on", args23, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"camera.wait_for", args24, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"camera.record", args25, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"camera.start_recording", args26, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"camera.show", args27, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.set", args28, 9, ARGS_NAMED, 0, 0, 1, 0},
  {"clipboard.set", args29, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.md5", args30, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha1", args31, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha256", args32, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha512", args33, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.hmac", args34, 4, ARGS_NAMED, 0, 1, 4, -1},
  {"crypto.crc32", args35, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.base64_encode", args36, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.base64_decode", args37, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_encode", args38, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_decode", args39, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.random_bytes", args40, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"date.iso", args41, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.format", args42, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.parse", args43, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.components", args44, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.make", args45, 8, ARGS_NAMED, 0, 1, 2, -1},
  {"date.add", args46, 9, ARGS_NAMED, 0, 1, 3, 1},
  {"date.difference", args47, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.start_of", args48, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"files.read", args49, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.write", args50, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.append", args51, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.lines", args52, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.exists", args53, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.info", args54, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.list", args55, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.mkdir", args56, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.remove", args57, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.move", args58, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.copy", args59, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.join", args60, 1, ARGS_LIST, 0, 1, 1, -1},
  {"files.basename", args61, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.dirname", args62, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.extension", args63, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.show", args64, 8, ARGS_NAMED, 0, 0, 1, 0},
  {"graphics.is_key_down", args65, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"graphics.clear", args66, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.line", args67, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.polyline", args68, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.polygon", args69, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.rect", args70, 7, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.rounded_rect", args71, 8, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.circle", args72, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.ellipse", args73, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.arc", args74, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.sector", args75, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.text", args76, 3, ARGS_NAMED, 0, 1, 4, -1},
  {"graphics.text_size", args77, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_font", args78, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.set_text_align", args79, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.rgb", args80, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.hsb", args81, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.set_color", args82, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_width", args83, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_cap", args84, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_join", args85, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_dash", args86, 1, ARGS_LIST, 0, 1, 1, -1},
  {"graphics.set_alpha", args87, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_blend", args88, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_smoothing", args89, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.translate", args90, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.rotate", args91, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.scale", args92, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.clip", args93, 6, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.new_image", args94, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.load_image", args95, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.decode_image", args96, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.draw_image", args97, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.draw_image_part", args98, 5, ARGS_NAMED, 0, 1, 9, -1},
  {"graphics.from_fractions", args99, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"image:draw", args100, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"image:save", args101, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:encode", args102, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:pixel", args103, 2, ARGS_LIST, 1, 1, 2, -1},
  {"image:set_pixel", args104, 2, ARGS_NAMED, 1, 1, 3, -1},
  {"image:map_pixels", args105, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"graphics.save_pdf", args106, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"haptics.play", args107, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"haptics.vibrate", args108, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"haptics.pattern", args109, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.find", args110, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"homekit.accessories", args111, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"homekit.scenes", args112, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.run_scene", args113, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"accessory:get", args114, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:has", args115, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:on_change", args116, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"http.get", args117, 5, ARGS_NAMED, 0, 1, 2, 1},
  {"http.post", args118, 6, ARGS_NAMED, 0, 1, 3, 2},
  {"http.request", args119, 8, ARGS_NAMED, 0, 1, 2, 1},
  {"http.fingerprint", args120, 2, ARGS_NAMED, 0, 1, 2, 1},
  {"http.url_encode", args121, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.encode", args122, 2, ARGS_VALUE, 0, 1, 2, 1},
  {"json.decode", args123, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"json.array", args124, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.object", args125, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"location.current", args126, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.watch", args127, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.distance", args128, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.bearing", args129, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.destination", args130, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"location.find", args131, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.address", args132, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"mqtt.connect", args133, 9, ARGS_NAMED, 0, 0, 2, 1},
  {"client:publish", args134, 4, ARGS_NAMED, 1, 0, 4, -1},
  {"client:subscribe", args135, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"client:unsubscribe", args136, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"client:receive", args137, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"music.play", args138, 12, ARGS_NAMED, 0, 0, 2, 1},
  {"music.save", args139, 11, ARGS_NAMED, 0, 0, 3, 2},
  {"music.length", args140, 10, ARGS_NAMED, 0, 0, 2, 1},
  {"music.chord", args141, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"music.scale", args142, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"music.number", args143, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.name", args144, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.pitch", args145, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.instrument", args146, 8, ARGS_NAMED, 0, 0, 3, 2},
  {"music.instruments", args147, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"nearby.host", args148, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"nearby.join", args149, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"phone:send", args150, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"phone:ask", args151, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"host:send", args152, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"notifications.notify", args153, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.schedule", args154, 10, ARGS_NAMED, 0, 1, 1, 0},
  {"notifications.cancel", args155, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"regex.find", args156, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.match", args157, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.test", args158, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gmatch", args159, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gsub", args160, 8, ARGS_NAMED, 0, 1, 8, -1},
  {"regex.split", args161, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.escape", args162, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"secrets.ask", args163, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.get", args164, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"secrets.set", args165, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.remove", args166, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.on", args167, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.wait_for", args168, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.steps", args169, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.read", args170, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.watch", args171, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sensors.record", args172, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"sensors.graph", args173, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.is_available", args174, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"shortcuts.run", args175, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"socket.connect", args176, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"connection:send", args177, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"connection:read_line", args178, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"connection:read", args179, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"connection:receive", args180, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.listen", args181, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"tcpserver:accept", args182, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.udp", args183, 2, ARGS_NAMED, 0, 0, 1, 0},
  {"udp:send", args184, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"udp:receive", args185, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"sound.on", args186, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.wait_for", args187, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.watch", args188, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.graph", args189, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.pitch", args190, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.watch_pitch", args191, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.classify", args192, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.watch_sounds", args193, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.record", args194, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.start_recording", args195, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.play", args196, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.beep", args197, 5, ARGS_NAMED, 0, 0, 3, 2},
  {"speech.say", args198, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"speech.voices", args199, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sqlite.open", args200, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"database:exec", args201, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:query", args202, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:rows", args203, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:first", args204, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:value", args205, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:transaction", args206, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"storage.get", args207, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.set", args208, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.update", args209, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.remove", args210, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"storage.keys", args211, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"storage.clear", args212, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"timers.start", args213, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.at", args214, 6, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.cancel", args215, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.on", args216, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.use", args217, 20, ARGS_NAMED, 0, 0, 2, 1},
  {"trigger.fire", args218, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.show", args219, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.push", args220, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.sheet", args221, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.find", args222, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.alert", args223, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.confirm", args224, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.prompt", args225, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"ui.share", args226, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.photo_picker", args227, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.file_picker", args228, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.after", args229, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.every", args230, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"widget:add", args231, 1, ARGS_LIST, 1, 0, 1, -1},
  {"widget:insert", args232, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"widget:remove", args233, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widget:draw", args234, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"vision.text", args235, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.classify", args236, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.faces", args237, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.animals", args238, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.bodies", args239, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.hands", args240, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.on", args241, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.wait_for", args242, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.watch", args243, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"webserver.start", args244, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"websocket.connect", args245, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"websocket:send", args246, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"websocket:receive", args247, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widgets.show", args248, 8, ARGS_NAMED, 0, 0, 2, 1},
  {"widgets.timeline", args249, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"zip.create", args250, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"zip.list", args251, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"zip.read", args252, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"zip.extract", args253, 3, ARGS_NAMED, 0, 1, 3, -1},
};
