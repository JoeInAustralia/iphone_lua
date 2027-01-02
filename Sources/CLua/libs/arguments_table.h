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
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_LIST, ARG_OPTIONAL, -1, 1},
  {"service", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args11[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_ANY, 0, -1, 1},
};

static const luart_argument args12[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args13[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args14[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args15[] = {
  {"type", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args16[] = {
  {"type", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args17[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"type", "", ARG_STRING, 0, -1, 1},
  {"port", "", ARG_INTEGER, 0, -1, 2},
  {"details", "", ARG_TABLE, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args18[] = {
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

static const luart_argument args19[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"time", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args20[] = {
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

static const luart_argument args21[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"month", "", ARG_STRING | ARG_INTEGER, 0, 1, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"leap_month", "", ARG_BOOLEAN, ARG_OPTIONAL, 1, -1},
  {"after", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args22[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"year", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args23[] = {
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

static const luart_argument args24[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"from", "", ARG_NUMBER, 0, -1, 1},
  {"to", "", ARG_NUMBER, 0, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args25[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"time", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"style", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args26[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"delay", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args27[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args28[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"sensitivity", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args29[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"sensitivity", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args30[] = {
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args31[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args32[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args33[] = {
  {"camera", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
  {"frames", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
  {"delay", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args34[] = {
  {"photos", "", ARG_LIST, 0, -1, 0},
  {"lights", "", ARG_LIST, 0, -1, 1},
  {"size", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 4},
  {"even_light", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args35[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"black", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"white", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args36[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"strength", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"flip_green", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args37[] = {
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 0},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args38[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args39[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args40[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args41[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args42[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args43[] = {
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

static const luart_argument args44[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args45[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args46[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args47[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args48[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args49[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 2},
  {"key", "", ARG_STRING, 0, -1, 1},
  {"algorithm", "", ARG_STRING, 0, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args50[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args51[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"urlsafe", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args52[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args53[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args54[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args55[] = {
  {"count", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args56[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args57[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args58[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args59[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args60[] = {
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
  {"year", "", ARG_INTEGER, 0, 0, -1},
  {"month", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"hour", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"min", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"sec", "", ARG_NUMBER, ARG_OPTIONAL, 0, -1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args61[] = {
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

static const luart_argument args62[] = {
  {"from", "", ARG_NUMBER, 0, -1, 1},
  {"to", "", ARG_NUMBER, 0, -1, 0},
  {"unit", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args63[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"unit", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args64[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args65[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args66[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args67[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args68[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args69[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args70[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args71[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args72[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"recursive", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args73[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args74[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args75[] = {
  {"...", "", ARG_STRING, ARG_VARIADIC, -1, 0},
};

static const luart_argument args76[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args77[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args78[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args79[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"fullscreen", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"frame_rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_draw", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_touch", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_key", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_resize", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args80[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args81[] = {
  {"color", "", ARG_COLOR, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args82[] = {
  {"from", "", ARG_POINT, 0, -1, 0},
  {"to", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args83[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args84[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args85[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args86[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args87[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args88[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radii", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args89[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args90[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args91[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args92[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
};

static const luart_argument args93[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 1},
  {"size", "", ARG_NUMBER, 0, -1, 0},
  {"style", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args94[] = {
  {"horizontal", "", ARG_STRING, 0, -1, 0},
  {"vertical", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args95[] = {
  {"red", "", ARG_NUMBER, 0, -1, 0},
  {"green", "", ARG_NUMBER, 0, -1, 1},
  {"blue", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args96[] = {
  {"hue", "", ARG_NUMBER, 0, -1, 0},
  {"saturation", "", ARG_NUMBER, 0, -1, 1},
  {"brightness", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args97[] = {
  {"color", "", ARG_COLOR, ARG_SUBJECT, -1, 0},
};

static const luart_argument args98[] = {
  {"line_width", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args99[] = {
  {"cap", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args100[] = {
  {"join", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args101[] = {
  {"...", "", ARG_NUMBER, ARG_OPTIONAL | ARG_VARIADIC, -1, 0},
};

static const luart_argument args102[] = {
  {"alpha", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args103[] = {
  {"mode", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args104[] = {
  {"smooth", "", ARG_BOOLEAN, ARG_SUBJECT, -1, 0},
};

static const luart_argument args105[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args106[] = {
  {"angle", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"around", "", ARG_POINT, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args107[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args108[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args109[] = {
  {"size", "", ARG_SIZE, 0, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args110[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args111[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args112[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args113[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"part", "", ARG_RECTANGLE, 0, -1, 1},
  {"at", "", ARG_POINT, 0, -1, 5},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 7},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 8},
};

static const luart_argument args114[] = {
  {"place", "", ARG_POINT | ARG_RECTANGLE, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
};

static const luart_argument args115[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args116[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args117[] = {
  {"format", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args118[] = {
  {"x", "", ARG_INTEGER, 0, -1, 0},
  {"y", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args119[] = {
  {"at", "", ARG_POINT, 0, -1, 0},
  {"color", "", ARG_COLOR, 0, -1, 2},
};

static const luart_argument args120[] = {
  {"change", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args121[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
  {"draw", "", ARG_FUNCTION, 0, -1, 2},
  {"pages", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args122[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args123[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"strength", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sharpness", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args124[] = {
  {"events", "", ARG_LIST, 0, -1, 0},
};

static const luart_argument args125[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args126[] = {
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args127[] = {
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args128[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args129[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args130[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args131[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args132[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args133[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING | ARG_TABLE, 0, -1, 1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args134[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"method", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"body", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"form", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args135[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args136[] = {
  {"value", "", ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args137[] = {
  {"value", "", ARG_ANY, 0, -1, 0},
  {"indent", "", ARG_INTEGER | ARG_STRING | ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args138[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args139[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args140[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args141[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args142[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"meters", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args143[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args144[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args145[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"bearing", "", ARG_NUMBER, 0, -1, 1},
  {"meters", "", ARG_NUMBER, 0, -1, 2},
};

static const luart_argument args146[] = {
  {"address", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args147[] = {
  {"position", "", ARG_POSITION, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args148[] = {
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

static const luart_argument args149[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 1},
  {"retain", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args150[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, 1},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args151[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args152[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args153[] = {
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

static const luart_argument args154[] = {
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

static const luart_argument args155[] = {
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

static const luart_argument args156[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"octave", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args157[] = {
  {"root", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"octaves", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args158[] = {
  {"note", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args159[] = {
  {"number", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args160[] = {
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args161[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"recordings", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"loop", "", ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"release", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"program", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"bank", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args162[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args163[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_join", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args164[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args165[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args166[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args167[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"camera", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args168[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"camera", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args169[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args170[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args171[] = {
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

static const luart_argument args172[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args173[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args174[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args175[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args176[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args177[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args178[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args179[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"replacement", "", ARG_STRING | ARG_TABLE | ARG_FUNCTION, 0, -1, 2},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 7},
};

static const luart_argument args180[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"separator", "", ARG_STRING, 0, -1, 1},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args181[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args182[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args183[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args184[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING, 0, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args185[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args186[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args187[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args188[] = {
  {"from", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"to", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args189[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args190[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args191[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"save", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args192[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args193[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args194[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"input", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args195[] = {
  {"type", "", ARG_STRING, 0, -1, 0},
  {"host", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args196[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args197[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args198[] = {
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args199[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args200[] = {
  {"host", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"port", "", ARG_INTEGER, 0, -1, 1},
  {"tls", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args201[] = {
  {"data", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args202[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args203[] = {
  {"count", "", ARG_INTEGER, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args204[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args205[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_connect", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args206[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args207[] = {
  {"port", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args208[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"host", "", ARG_STRING, 0, -1, 1},
  {"port", "", ARG_INTEGER, 0, -1, 2},
};

static const luart_argument args209[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args210[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args211[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args212[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args213[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args214[] = {
  {"level", "", ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args215[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args216[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args217[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args218[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args219[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args220[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args221[] = {
  {"pitch", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"tone", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args222[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"voice", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"speed", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"pitch", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args223[] = {
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args224[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"readonly", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args225[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args226[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args227[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args228[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args229[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args230[] = {
  {"run", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args231[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"default", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args232[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_ANY, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args233[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"change", "", ARG_FUNCTION, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args234[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args235[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args236[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args237[] = {
  {"seconds", "", ARG_NUMBER, 0, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args238[] = {
  {"time", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args239[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args240[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args241[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args242[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args243[] = {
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
  {"device", "device|peripheral", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, -1},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args244[] = {
  {"source", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"data", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args245[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args246[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args247[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"locked", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"on_dismiss", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args248[] = {
  {"id", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args249[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"buttons", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args250[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"action", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args251[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"placeholder", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args252[] = {
  {"text", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"url", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"file", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"files", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"image", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args253[] = {
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args254[] = {
  {"types", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args255[] = {
  {"delay", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args256[] = {
  {"interval", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args257[] = {
  {"...", "widget", ARG_OBJECT, ARG_VARIADIC, -1, 0},
};

static const luart_argument args258[] = {
  {"widget", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"index", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args259[] = {
  {"widget", "widget", ARG_OBJECT | ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args260[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args261[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args262[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args263[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args264[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args265[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args266[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args267[] = {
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

static const luart_argument args268[] = {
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

static const luart_argument args269[] = {
  {"sight", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args270[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_request", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args271[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"protocols", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args272[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args273[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args274[] = {
  {"contents", "widget", ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"small", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"medium", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"large", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"tap", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args275[] = {
  {"entries", "", ARG_TABLE, 0, -1, 0},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args276[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"files", "", ARG_LIST, 0, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args277[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args278[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"file", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args279[] = {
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
  {"bluetooth.advertise", args10, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"peripheral:write", args11, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"peripheral:read", args12, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"peripheral:on_value", args13, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"peripheral:on_subscription", args14, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"bonjour.services", args15, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"bonjour.watch", args16, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"bonjour.advertise", args17, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.convert", args18, 13, ARGS_NAMED, 0, 0, 5, -1},
  {"calendar.components", args19, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.make", args20, 12, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.next", args21, 8, ARGS_NAMED, 0, 0, 5, -1},
  {"calendar.months", args22, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.add", args23, 10, ARGS_NAMED, 0, 0, 3, 2},
  {"calendar.difference", args24, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.format", args25, 5, ARGS_NAMED, 0, 0, 5, -1},
  {"camera.take_photo", args26, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"camera.save_to_photos", args27, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.on", args28, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"camera.wait_for", args29, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"camera.brightness", args30, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.watch_brightness", args31, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"camera.graph_brightness", args32, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"camera.depth", args33, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"camera.relief", args34, 6, ARGS_NAMED, 0, 0, 6, -1},
  {"surface:save_height_map", args35, 5, ARGS_NAMED, 1, 1, 5, -1},
  {"surface:save_normal_map", args36, 5, ARGS_NAMED, 1, 1, 5, -1},
  {"surface:height_range", args37, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"surface:height_at", args38, 2, ARGS_LIST, 1, 1, 2, -1},
  {"surface:distance_at", args39, 2, ARGS_LIST, 1, 1, 2, -1},
  {"camera.record", args40, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"camera.start_recording", args41, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"camera.show", args42, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.set", args43, 9, ARGS_NAMED, 0, 0, 1, 0},
  {"clipboard.set", args44, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.md5", args45, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha1", args46, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha256", args47, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha512", args48, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.hmac", args49, 4, ARGS_NAMED, 0, 1, 4, -1},
  {"crypto.crc32", args50, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.base64_encode", args51, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.base64_decode", args52, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_encode", args53, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_decode", args54, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.random_bytes", args55, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"date.iso", args56, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.format", args57, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.parse", args58, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.components", args59, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.make", args60, 8, ARGS_NAMED, 0, 1, 2, -1},
  {"date.add", args61, 9, ARGS_NAMED, 0, 1, 3, 1},
  {"date.difference", args62, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.start_of", args63, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"files.read", args64, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.write", args65, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.append", args66, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.lines", args67, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.exists", args68, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.info", args69, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.list", args70, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.mkdir", args71, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.remove", args72, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.move", args73, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.copy", args74, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.join", args75, 1, ARGS_LIST, 0, 1, 1, -1},
  {"files.basename", args76, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.dirname", args77, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.extension", args78, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.show", args79, 8, ARGS_NAMED, 0, 0, 1, 0},
  {"graphics.is_key_down", args80, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"graphics.clear", args81, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.line", args82, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.polyline", args83, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.polygon", args84, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.rect", args85, 7, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.rounded_rect", args86, 8, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.circle", args87, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.ellipse", args88, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.arc", args89, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.sector", args90, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.text", args91, 3, ARGS_NAMED, 0, 1, 4, -1},
  {"graphics.text_size", args92, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_font", args93, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.set_text_align", args94, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.rgb", args95, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.hsb", args96, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.set_color", args97, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_width", args98, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_cap", args99, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_join", args100, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_dash", args101, 1, ARGS_LIST, 0, 1, 1, -1},
  {"graphics.set_alpha", args102, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_blend", args103, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_smoothing", args104, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.translate", args105, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.rotate", args106, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.scale", args107, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.clip", args108, 6, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.new_image", args109, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.load_image", args110, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.decode_image", args111, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.draw_image", args112, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.draw_image_part", args113, 5, ARGS_NAMED, 0, 1, 9, -1},
  {"graphics.from_fractions", args114, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"image:draw", args115, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"image:save", args116, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:encode", args117, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:pixel", args118, 2, ARGS_LIST, 1, 1, 2, -1},
  {"image:set_pixel", args119, 2, ARGS_NAMED, 1, 1, 3, -1},
  {"image:map_pixels", args120, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"graphics.save_pdf", args121, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"haptics.play", args122, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"haptics.vibrate", args123, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"haptics.pattern", args124, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.find", args125, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"homekit.accessories", args126, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"homekit.scenes", args127, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.run_scene", args128, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"accessory:get", args129, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:has", args130, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:on_change", args131, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"http.get", args132, 5, ARGS_NAMED, 0, 1, 2, 1},
  {"http.post", args133, 6, ARGS_NAMED, 0, 1, 3, 2},
  {"http.request", args134, 8, ARGS_NAMED, 0, 1, 2, 1},
  {"http.fingerprint", args135, 2, ARGS_NAMED, 0, 1, 2, 1},
  {"http.url_encode", args136, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.encode", args137, 2, ARGS_VALUE, 0, 1, 2, 1},
  {"json.decode", args138, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"json.array", args139, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.object", args140, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"location.current", args141, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.watch", args142, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.distance", args143, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.bearing", args144, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.destination", args145, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"location.find", args146, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.address", args147, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"mqtt.connect", args148, 9, ARGS_NAMED, 0, 0, 2, 1},
  {"client:publish", args149, 4, ARGS_NAMED, 1, 0, 4, -1},
  {"client:subscribe", args150, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"client:unsubscribe", args151, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"client:receive", args152, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"music.play", args153, 12, ARGS_NAMED, 0, 0, 2, 1},
  {"music.save", args154, 11, ARGS_NAMED, 0, 0, 3, 2},
  {"music.length", args155, 10, ARGS_NAMED, 0, 0, 2, 1},
  {"music.chord", args156, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"music.scale", args157, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"music.number", args158, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.name", args159, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.pitch", args160, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.instrument", args161, 8, ARGS_NAMED, 0, 0, 3, 2},
  {"music.instruments", args162, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"nearby.host", args163, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"nearby.join", args164, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"phone:send", args165, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"phone:ask", args166, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"phone:read_position", args167, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"phone:on_position", args168, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"host:send", args169, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"notifications.notify", args170, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.schedule", args171, 11, ARGS_NAMED, 0, 1, 1, 0},
  {"notifications.cancel", args172, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.cancel_all", args173, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"notifications.pending", args174, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"regex.find", args175, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.match", args176, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.test", args177, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gmatch", args178, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gsub", args179, 8, ARGS_NAMED, 0, 1, 8, -1},
  {"regex.split", args180, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.escape", args181, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"secrets.ask", args182, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.get", args183, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"secrets.set", args184, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.remove", args185, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.on", args186, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.wait_for", args187, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.steps", args188, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.read", args189, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.watch", args190, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sensors.record", args191, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"sensors.graph", args192, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.is_available", args193, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"shortcuts.run", args194, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"smart_home.pair", args195, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"smart_home.connect", args196, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"home:find", args197, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"home:accessories", args198, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"home:run_scene", args199, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.connect", args200, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"connection:send", args201, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"connection:read_line", args202, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"connection:read", args203, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"connection:receive", args204, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.listen", args205, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"tcpserver:accept", args206, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.udp", args207, 2, ARGS_NAMED, 0, 0, 1, 0},
  {"udp:send", args208, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"udp:receive", args209, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"sound.on", args210, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.wait_for", args211, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.watch", args212, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.graph", args213, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.pitch", args214, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.watch_pitch", args215, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.classify", args216, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.watch_sounds", args217, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.record", args218, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.start_recording", args219, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.play", args220, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.beep", args221, 5, ARGS_NAMED, 0, 0, 3, 2},
  {"speech.say", args222, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"speech.voices", args223, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sqlite.open", args224, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"database:exec", args225, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:query", args226, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:rows", args227, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:first", args228, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:value", args229, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:transaction", args230, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"storage.get", args231, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.set", args232, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.update", args233, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.remove", args234, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"storage.keys", args235, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"storage.clear", args236, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"timers.start", args237, 6, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.at", args238, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.pending", args239, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"timers.cancel", args240, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"timers.cancel_all", args241, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.on", args242, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.use", args243, 20, ARGS_NAMED, 0, 0, 2, 1},
  {"trigger.fire", args244, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.show", args245, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.push", args246, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.sheet", args247, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.find", args248, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.alert", args249, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.confirm", args250, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.prompt", args251, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"ui.share", args252, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.photo_picker", args253, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.file_picker", args254, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.after", args255, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.every", args256, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"widget:add", args257, 1, ARGS_LIST, 1, 0, 1, -1},
  {"widget:insert", args258, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"widget:remove", args259, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widget:draw", args260, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"vision.text", args261, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.classify", args262, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.faces", args263, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.animals", args264, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.bodies", args265, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.hands", args266, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.on", args267, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.wait_for", args268, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.watch", args269, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"webserver.start", args270, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"websocket.connect", args271, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"websocket:send", args272, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"websocket:receive", args273, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widgets.show", args274, 8, ARGS_NAMED, 0, 0, 2, 1},
  {"widgets.timeline", args275, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"zip.create", args276, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"zip.list", args277, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"zip.read", args278, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"zip.extract", args279, 3, ARGS_NAMED, 0, 1, 3, -1},
};
