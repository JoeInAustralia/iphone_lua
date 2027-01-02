/* Generated from Sources/LuaMetadata/Libraries by Scripts/embed-arguments.py. Do not edit. */

static const luart_argument args0[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args1[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args2[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"services", "", ARG_LIST, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args3[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"services", "", ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args4[] = {
  {"device", "device", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"services", "", ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args5[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"signal", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"services", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args6[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args7[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args8[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING | ARG_NUMBER | ARG_TABLE, 0, -1, 1},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args9[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING | ARG_NUMBER | ARG_TABLE, 0, -1, 1},
  {"answer", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args10[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args11[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args12[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_LIST, ARG_OPTIONAL, -1, 1},
  {"service", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args13[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_ANY, 0, -1, 1},
};

static const luart_argument args14[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args15[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args16[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args17[] = {
  {"type", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args18[] = {
  {"type", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args19[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"type", "", ARG_STRING, 0, -1, 1},
  {"port", "", ARG_INTEGER, 0, -1, 2},
  {"details", "", ARG_TABLE, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args20[] = {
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

static const luart_argument args21[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"time", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args22[] = {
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

static const luart_argument args23[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"month", "", ARG_STRING | ARG_INTEGER, 0, 1, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 1, -1},
  {"leap_month", "", ARG_BOOLEAN, ARG_OPTIONAL, 1, -1},
  {"after", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args24[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"year", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args25[] = {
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

static const luart_argument args26[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"from", "", ARG_NUMBER, 0, -1, 1},
  {"to", "", ARG_NUMBER, 0, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args27[] = {
  {"calendar", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"time", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"style", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"timezone", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args28[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"delay", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args29[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args30[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"sensitivity", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args31[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"sensitivity", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args32[] = {
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args33[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args34[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args35[] = {
  {"camera", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
  {"frames", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
  {"delay", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args36[] = {
  {"photos", "", ARG_LIST, 0, -1, 0},
  {"lights", "", ARG_LIST, 0, -1, 1},
  {"size", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"area", "", ARG_TABLE, ARG_OPTIONAL, -1, 4},
  {"even_light", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args37[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"black", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"white", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args38[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
  {"strength", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"flip_green", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args39[] = {
  {"flatten", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 0},
  {"smooth", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args40[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args41[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args42[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args43[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"sound", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args44[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args45[] = {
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

static const luart_argument args46[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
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
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args50[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args51[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 2},
  {"key", "", ARG_STRING, 0, -1, 1},
  {"algorithm", "", ARG_STRING, 0, -1, 0},
  {"binary", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args52[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args53[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"urlsafe", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args54[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args55[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args56[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args57[] = {
  {"count", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args58[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args59[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args60[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"format", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args61[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args62[] = {
  {"date", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
  {"year", "", ARG_INTEGER, 0, 0, -1},
  {"month", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"day", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"hour", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"min", "", ARG_INTEGER, ARG_OPTIONAL, 0, -1},
  {"sec", "", ARG_NUMBER, ARG_OPTIONAL, 0, -1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args63[] = {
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

static const luart_argument args64[] = {
  {"from", "", ARG_NUMBER, 0, -1, 1},
  {"to", "", ARG_NUMBER, 0, -1, 0},
  {"unit", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args65[] = {
  {"time", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"unit", "", ARG_STRING, 0, -1, 1},
  {"utc", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args66[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args67[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args68[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"data", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args69[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args70[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args71[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args72[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args73[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args74[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"recursive", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args75[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args76[] = {
  {"from", "", ARG_STRING, 0, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args77[] = {
  {"...", "", ARG_STRING, ARG_VARIADIC, -1, 0},
};

static const luart_argument args78[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args79[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args80[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args81[] = {
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"fullscreen", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"frame_rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_draw", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_touch", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_key", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_resize", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args82[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args83[] = {
  {"color", "", ARG_COLOR, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args84[] = {
  {"from", "", ARG_POINT, 0, -1, 0},
  {"to", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args85[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args86[] = {
  {"points", "", ARG_TABLE, 0, -1, 0},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 1},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args87[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args88[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args89[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args90[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radii", "", ARG_POINT, 0, -1, 2},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 4},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args91[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args92[] = {
  {"center", "", ARG_POINT, 0, -1, 0},
  {"radius", "", ARG_NUMBER, 0, -1, 2},
  {"start_angle", "", ARG_NUMBER, 0, -1, 3},
  {"end_angle", "", ARG_NUMBER, 0, -1, 4},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 5},
  {"line_width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args93[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"color", "", ARG_COLOR, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args94[] = {
  {"text", "", ARG_ANY, ARG_SUBJECT, -1, 0},
};

static const luart_argument args95[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 1},
  {"size", "", ARG_NUMBER, 0, -1, 0},
  {"style", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args96[] = {
  {"horizontal", "", ARG_STRING, 0, -1, 0},
  {"vertical", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args97[] = {
  {"red", "", ARG_NUMBER, 0, -1, 0},
  {"green", "", ARG_NUMBER, 0, -1, 1},
  {"blue", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args98[] = {
  {"hue", "", ARG_NUMBER, 0, -1, 0},
  {"saturation", "", ARG_NUMBER, 0, -1, 1},
  {"brightness", "", ARG_NUMBER, 0, -1, 2},
  {"alpha", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args99[] = {
  {"color", "", ARG_COLOR, ARG_SUBJECT, -1, 0},
};

static const luart_argument args100[] = {
  {"line_width", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args101[] = {
  {"cap", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args102[] = {
  {"join", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args103[] = {
  {"...", "", ARG_NUMBER, ARG_OPTIONAL | ARG_VARIADIC, -1, 0},
};

static const luart_argument args104[] = {
  {"alpha", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args105[] = {
  {"mode", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args106[] = {
  {"smooth", "", ARG_BOOLEAN, ARG_SUBJECT, -1, 0},
};

static const luart_argument args107[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, 0, -1, 1},
};

static const luart_argument args108[] = {
  {"angle", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"around", "", ARG_POINT, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args109[] = {
  {"x", "", ARG_NUMBER, 0, -1, 0},
  {"y", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args110[] = {
  {"box", "", ARG_RECTANGLE, ARG_OPTIONAL, -1, 0},
  {"x", "", ARG_NUMBER, 0, 0, -1},
  {"y", "", ARG_NUMBER, 0, 0, -1},
  {"width", "", ARG_NUMBER, 0, 0, -1},
  {"height", "", ARG_NUMBER, 0, 0, -1},
  {"corner_radius", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args111[] = {
  {"size", "", ARG_SIZE, 0, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args112[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args113[] = {
  {"data", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scale", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args114[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"at", "", ARG_POINT, 0, -1, 1},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 3},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 4},
};

static const luart_argument args115[] = {
  {"image", "image", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"part", "", ARG_RECTANGLE, 0, -1, 1},
  {"at", "", ARG_POINT, 0, -1, 5},
  {"width", "", ARG_NUMBER, ARG_OPTIONAL, -1, 7},
  {"height", "", ARG_NUMBER, ARG_OPTIONAL, -1, 8},
};

static const luart_argument args116[] = {
  {"place", "", ARG_POINT | ARG_RECTANGLE, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
};

static const luart_argument args117[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args118[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args119[] = {
  {"format", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"quality", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args120[] = {
  {"x", "", ARG_INTEGER, 0, -1, 0},
  {"y", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args121[] = {
  {"at", "", ARG_POINT, 0, -1, 0},
  {"color", "", ARG_COLOR, 0, -1, 2},
};

static const luart_argument args122[] = {
  {"change", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args123[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_SIZE, 0, -1, 1},
  {"draw", "", ARG_FUNCTION, 0, -1, 2},
  {"pages", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args124[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args125[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"strength", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"sharpness", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args126[] = {
  {"events", "", ARG_LIST, 0, -1, 0},
};

static const luart_argument args127[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args128[] = {
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args129[] = {
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args130[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"home", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args131[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args132[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args133[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"value", "", ARG_ANY, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args134[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args135[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING | ARG_TABLE, 0, -1, 1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args136[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"method", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"query", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"body", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"form", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args137[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args138[] = {
  {"value", "", ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args139[] = {
  {"value", "", ARG_ANY, 0, -1, 0},
  {"indent", "", ARG_INTEGER | ARG_STRING | ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args140[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args141[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args142[] = {
  {"table", "", ARG_TABLE, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args143[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args144[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"meters", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args145[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args146[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"to", "", ARG_POSITION, 0, -1, 1},
};

static const luart_argument args147[] = {
  {"from", "", ARG_POSITION, 0, -1, 0},
  {"bearing", "", ARG_NUMBER, 0, -1, 1},
  {"meters", "", ARG_NUMBER, 0, -1, 2},
};

static const luart_argument args148[] = {
  {"address", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args149[] = {
  {"position", "", ARG_POSITION, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args150[] = {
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

static const luart_argument args151[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 1},
  {"retain", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args152[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, 1},
  {"qos", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args153[] = {
  {"topic", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args154[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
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
  {"loop", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args156[] = {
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

static const luart_argument args157[] = {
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

static const luart_argument args158[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"octave", "", ARG_INTEGER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args159[] = {
  {"root", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"octaves", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args160[] = {
  {"note", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args161[] = {
  {"number", "", ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args162[] = {
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args163[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"recordings", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
  {"note", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"loop", "", ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"release", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"program", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"bank", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args164[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args165[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_join", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args166[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_leave", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"allow", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args167[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args168[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args169[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"camera", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args170[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"camera", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args171[] = {
  {"value", "", ARG_BOOLEAN | ARG_NUMBER | ARG_STRING | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args172[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"body", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args173[] = {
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

static const luart_argument args174[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args175[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args176[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args177[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args178[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"start", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args179[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args180[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
};

static const luart_argument args181[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"pattern", "", ARG_STRING, 0, -1, 1},
  {"replacement", "", ARG_STRING | ARG_TABLE | ARG_FUNCTION, 0, -1, 2},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 3},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 7},
};

static const luart_argument args182[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"separator", "", ARG_STRING, 0, -1, 1},
  {"limit", "", ARG_INTEGER, ARG_OPTIONAL, -1, 2},
  {"ignore_case", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 3},
  {"multiline", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 4},
  {"dot_all", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 5},
  {"free_spacing", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 6},
};

static const luart_argument args183[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args184[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args185[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args186[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_STRING, 0, -1, 1},
  {"confirm", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args187[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args188[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args189[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"every", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"activity", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args190[] = {
  {"from", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
  {"to", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args191[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args192[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args193[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"save", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args194[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args195[] = {
  {"sensor", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args196[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"input", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args197[] = {
  {"type", "", ARG_STRING, 0, -1, 0},
  {"host", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args198[] = {
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args199[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args200[] = {
  {"room", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args201[] = {
  {"name", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args202[] = {
  {"host", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"port", "", ARG_INTEGER, 0, -1, 1},
  {"tls", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args203[] = {
  {"data", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
};

static const luart_argument args204[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args205[] = {
  {"count", "", ARG_INTEGER, 0, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args206[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args207[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_connect", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_data", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args208[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args209[] = {
  {"port", "", ARG_INTEGER, ARG_OPTIONAL, -1, -1},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args210[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"host", "", ARG_STRING, 0, -1, 1},
  {"port", "", ARG_INTEGER, 0, -1, 2},
};

static const luart_argument args211[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args212[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args213[] = {
  {"trigger", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"name", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"gap", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args214[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args215[] = {
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args216[] = {
  {"level", "", ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
};

static const luart_argument args217[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"level", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args218[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args219[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args220[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args221[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args222[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args223[] = {
  {"pitch", "", ARG_STRING | ARG_NUMBER, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"seconds", "", ARG_NUMBER, ARG_OPTIONAL, -1, 1},
  {"tone", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args224[] = {
  {"text", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"voice", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"speed", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"pitch", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"volume", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"wait", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args225[] = {
  {"language", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args226[] = {
  {"path", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"readonly", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 1},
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
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args231[] = {
  {"sql", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"values", "", ARG_TABLE, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args232[] = {
  {"run", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args233[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"default", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args234[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"value", "", ARG_ANY, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args235[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"change", "", ARG_FUNCTION, 0, -1, 1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args236[] = {
  {"key", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args237[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args238[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args239[] = {
  {"seconds", "", ARG_NUMBER, 0, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args240[] = {
  {"time", "", ARG_STRING | ARG_NUMBER, ARG_SUBJECT, -1, 0},
  {"title", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"repeats", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"button", "", ARG_STRING | ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"snooze", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"id", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args241[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args242[] = {
  {"id", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args243[] = {
  {"scope", "", ARG_STRING, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args244[] = {
  {"on_event", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args245[] = {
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

static const luart_argument args246[] = {
  {"source", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"data", "", ARG_ANY, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args247[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args248[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
};

static const luart_argument args249[] = {
  {"screen", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"size", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"locked", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"on_dismiss", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args250[] = {
  {"id", "", ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args251[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"buttons", "", ARG_STRING | ARG_LIST, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args252[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"action", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args253[] = {
  {"title", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"message", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
  {"text", "", ARG_STRING, ARG_OPTIONAL, -1, 2},
  {"placeholder", "", ARG_STRING, ARG_OPTIONAL, -1, 3},
};

static const luart_argument args254[] = {
  {"text", "", ARG_STRING, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"url", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"file", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"files", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"image", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args255[] = {
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args256[] = {
  {"types", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"multiple", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"folder", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args257[] = {
  {"delay", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args258[] = {
  {"interval", "", ARG_NUMBER, 0, -1, 0},
  {"call", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args259[] = {
  {"...", "widget", ARG_OBJECT, ARG_VARIADIC, -1, 0},
};

static const luart_argument args260[] = {
  {"widget", "widget", ARG_OBJECT, ARG_SUBJECT, -1, 0},
  {"index", "", ARG_INTEGER, 0, -1, 1},
};

static const luart_argument args261[] = {
  {"widget", "widget", ARG_OBJECT | ARG_INTEGER, ARG_SUBJECT, -1, 0},
};

static const luart_argument args262[] = {
  {"draw", "", ARG_FUNCTION, ARG_SUBJECT, -1, 0},
};

static const luart_argument args263[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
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
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args268[] = {
  {"picture", "image", ARG_STRING | ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args269[] = {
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

static const luart_argument args270[] = {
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

static const luart_argument args271[] = {
  {"sight", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_event", "", ARG_FUNCTION, 0, -1, 1},
  {"rate", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"languages", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"fast", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, -1},
  {"confidence", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args272[] = {
  {"port", "", ARG_INTEGER, 0, -1, 0},
  {"on_request", "", ARG_FUNCTION, 0, -1, 1},
};

static const luart_argument args273[] = {
  {"url", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"on_message", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"on_close", "", ARG_FUNCTION, ARG_OPTIONAL, -1, -1},
  {"headers", "", ARG_TABLE, ARG_OPTIONAL, -1, -1},
  {"protocols", "", ARG_LIST, ARG_OPTIONAL, -1, -1},
  {"trust", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args274[] = {
  {"message", "", ARG_STRING | ARG_NUMBER | ARG_BOOLEAN | ARG_TABLE, 0, -1, 0},
  {"type", "", ARG_STRING, ARG_OPTIONAL, -1, 1},
};

static const luart_argument args275[] = {
  {"timeout", "", ARG_NUMBER, ARG_OPTIONAL, -1, 0},
};

static const luart_argument args276[] = {
  {"contents", "widget", ARG_OBJECT, ARG_OPTIONAL | ARG_SUBJECT, -1, 0},
  {"small", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"medium", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"large", "widget", ARG_OBJECT, ARG_OPTIONAL, -1, -1},
  {"tap", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
  {"background", "", ARG_COLOR, ARG_OPTIONAL, -1, -1},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args277[] = {
  {"entries", "", ARG_TABLE, 0, -1, 0},
  {"refresh", "", ARG_NUMBER, ARG_OPTIONAL, -1, -1},
  {"script", "", ARG_STRING, ARG_OPTIONAL, -1, -1},
};

static const luart_argument args278[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"files", "", ARG_LIST, 0, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_argument args279[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
};

static const luart_argument args280[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"file", "", ARG_STRING, 0, -1, 1},
};

static const luart_argument args281[] = {
  {"path", "", ARG_STRING, ARG_SUBJECT, -1, 0},
  {"to", "", ARG_STRING, 0, -1, 1},
  {"overwrite", "", ARG_BOOLEAN, ARG_OPTIONAL, -1, 2},
};

static const luart_function functions[] = {
  {"app.capability", args0, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"app.is_available", args1, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"bluetooth.devices", args2, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"bluetooth.find", args3, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"bluetooth.connect", args4, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"bluetooth.watch", args5, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"device:connect", args6, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"device:read", args7, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"device:write", args8, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"device:ask", args9, 5, ARGS_NAMED, 1, 0, 3, 2},
  {"device:on_value", args10, 4, ARGS_NAMED, 1, 0, 4, -1},
  {"device:on_connection", args11, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"bluetooth.advertise", args12, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"peripheral:write", args13, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"peripheral:read", args14, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"peripheral:on_value", args15, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"peripheral:on_subscription", args16, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"bonjour.services", args17, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"bonjour.watch", args18, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"bonjour.advertise", args19, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.convert", args20, 13, ARGS_NAMED, 0, 0, 5, -1},
  {"calendar.components", args21, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.make", args22, 12, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.next", args23, 8, ARGS_NAMED, 0, 0, 5, -1},
  {"calendar.months", args24, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.add", args25, 10, ARGS_NAMED, 0, 0, 3, 2},
  {"calendar.difference", args26, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"calendar.format", args27, 5, ARGS_NAMED, 0, 0, 5, -1},
  {"camera.take_photo", args28, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"camera.save_to_photos", args29, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.on", args30, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"camera.wait_for", args31, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"camera.brightness", args32, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.watch_brightness", args33, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"camera.graph_brightness", args34, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"camera.depth", args35, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"camera.relief", args36, 6, ARGS_NAMED, 0, 0, 6, -1},
  {"surface:save_height_map", args37, 5, ARGS_NAMED, 1, 1, 5, -1},
  {"surface:save_normal_map", args38, 5, ARGS_NAMED, 1, 1, 5, -1},
  {"surface:height_range", args39, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"surface:height_at", args40, 2, ARGS_LIST, 1, 1, 2, -1},
  {"surface:distance_at", args41, 2, ARGS_LIST, 1, 1, 2, -1},
  {"camera.record", args42, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"camera.start_recording", args43, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"camera.show", args44, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"camera.set", args45, 9, ARGS_NAMED, 0, 0, 1, 0},
  {"clipboard.set", args46, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.md5", args47, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha1", args48, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha256", args49, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.sha512", args50, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.hmac", args51, 4, ARGS_NAMED, 0, 1, 4, -1},
  {"crypto.crc32", args52, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.base64_encode", args53, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"crypto.base64_decode", args54, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_encode", args55, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.hex_decode", args56, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"crypto.random_bytes", args57, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"date.iso", args58, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.format", args59, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.parse", args60, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.components", args61, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"date.make", args62, 8, ARGS_NAMED, 0, 1, 2, -1},
  {"date.add", args63, 9, ARGS_NAMED, 0, 1, 3, 1},
  {"date.difference", args64, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"date.start_of", args65, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"files.read", args66, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.write", args67, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.append", args68, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.lines", args69, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.exists", args70, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.info", args71, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.list", args72, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.mkdir", args73, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.remove", args74, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.move", args75, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.copy", args76, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"files.join", args77, 1, ARGS_LIST, 0, 1, 1, -1},
  {"files.basename", args78, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.dirname", args79, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"files.extension", args80, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.show", args81, 8, ARGS_NAMED, 0, 0, 1, 0},
  {"graphics.is_key_down", args82, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"graphics.clear", args83, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.line", args84, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.polyline", args85, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.polygon", args86, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.rect", args87, 7, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.rounded_rect", args88, 8, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.circle", args89, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.ellipse", args90, 4, ARGS_NAMED, 0, 1, 6, -1},
  {"graphics.arc", args91, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.sector", args92, 6, ARGS_NAMED, 0, 1, 7, -1},
  {"graphics.text", args93, 3, ARGS_NAMED, 0, 1, 4, -1},
  {"graphics.text_size", args94, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_font", args95, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.set_text_align", args96, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.rgb", args97, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.hsb", args98, 4, ARGS_LIST, 0, 1, 4, -1},
  {"graphics.set_color", args99, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_width", args100, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_cap", args101, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_line_join", args102, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_dash", args103, 1, ARGS_LIST, 0, 1, 1, -1},
  {"graphics.set_alpha", args104, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_blend", args105, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.set_smoothing", args106, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"graphics.translate", args107, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.rotate", args108, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.scale", args109, 2, ARGS_LIST, 0, 1, 2, -1},
  {"graphics.clip", args110, 6, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.new_image", args111, 2, ARGS_NAMED, 0, 1, 3, -1},
  {"graphics.load_image", args112, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.decode_image", args113, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"graphics.draw_image", args114, 4, ARGS_NAMED, 0, 1, 5, -1},
  {"graphics.draw_image_part", args115, 5, ARGS_NAMED, 0, 1, 9, -1},
  {"graphics.from_fractions", args116, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"image:draw", args117, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"image:save", args118, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:encode", args119, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"image:pixel", args120, 2, ARGS_LIST, 1, 1, 2, -1},
  {"image:set_pixel", args121, 2, ARGS_NAMED, 1, 1, 3, -1},
  {"image:map_pixels", args122, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"graphics.save_pdf", args123, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"haptics.play", args124, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"haptics.vibrate", args125, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"haptics.pattern", args126, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.find", args127, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"homekit.accessories", args128, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"homekit.scenes", args129, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"homekit.run_scene", args130, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"accessory:get", args131, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:has", args132, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"accessory:on_change", args133, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"http.get", args134, 5, ARGS_NAMED, 0, 1, 2, 1},
  {"http.post", args135, 6, ARGS_NAMED, 0, 1, 3, 2},
  {"http.request", args136, 8, ARGS_NAMED, 0, 1, 2, 1},
  {"http.fingerprint", args137, 2, ARGS_NAMED, 0, 1, 2, 1},
  {"http.url_encode", args138, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.encode", args139, 2, ARGS_VALUE, 0, 1, 2, 1},
  {"json.decode", args140, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"json.array", args141, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"json.object", args142, 1, ARGS_VALUE, 0, 1, 1, -1},
  {"location.current", args143, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.watch", args144, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.distance", args145, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.bearing", args146, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"location.destination", args147, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"location.find", args148, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"location.address", args149, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"mqtt.connect", args150, 9, ARGS_NAMED, 0, 0, 2, 1},
  {"client:publish", args151, 4, ARGS_NAMED, 1, 0, 4, -1},
  {"client:subscribe", args152, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"client:unsubscribe", args153, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"client:receive", args154, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"music.play", args155, 12, ARGS_NAMED, 0, 0, 2, 1},
  {"music.save", args156, 11, ARGS_NAMED, 0, 0, 3, 2},
  {"music.length", args157, 10, ARGS_NAMED, 0, 0, 2, 1},
  {"music.chord", args158, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"music.scale", args159, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"music.number", args160, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.name", args161, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.pitch", args162, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"music.instrument", args163, 8, ARGS_NAMED, 0, 0, 3, 2},
  {"music.instruments", args164, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"nearby.host", args165, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"nearby.join", args166, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"phone:send", args167, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"phone:ask", args168, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"phone:read_position", args169, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"phone:on_position", args170, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"host:send", args171, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"notifications.notify", args172, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.schedule", args173, 11, ARGS_NAMED, 0, 1, 1, 0},
  {"notifications.cancel", args174, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"notifications.cancel_all", args175, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"notifications.pending", args176, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"regex.find", args177, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.match", args178, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.test", args179, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gmatch", args180, 6, ARGS_NAMED, 0, 1, 6, -1},
  {"regex.gsub", args181, 8, ARGS_NAMED, 0, 1, 8, -1},
  {"regex.split", args182, 7, ARGS_NAMED, 0, 1, 7, -1},
  {"regex.escape", args183, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"secrets.ask", args184, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.get", args185, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"secrets.set", args186, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"secrets.remove", args187, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.on", args188, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.wait_for", args189, 4, ARGS_NAMED, 0, 0, 3, 2},
  {"sensors.steps", args190, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.read", args191, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sensors.watch", args192, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sensors.record", args193, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"sensors.graph", args194, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sensors.is_available", args195, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"shortcuts.run", args196, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"smart_home.pair", args197, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"smart_home.connect", args198, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"home:find", args199, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"home:accessories", args200, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"home:run_scene", args201, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.connect", args202, 7, ARGS_NAMED, 0, 0, 3, 2},
  {"connection:send", args203, 1, ARGS_VALUE, 1, 0, 1, -1},
  {"connection:read_line", args204, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"connection:read", args205, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"connection:receive", args206, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.listen", args207, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"tcpserver:accept", args208, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"socket.udp", args209, 2, ARGS_NAMED, 0, 0, 1, 0},
  {"udp:send", args210, 3, ARGS_NAMED, 1, 0, 3, -1},
  {"udp:receive", args211, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"sound.on", args212, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.wait_for", args213, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"sound.watch", args214, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.graph", args215, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.pitch", args216, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sound.watch_pitch", args217, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.classify", args218, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.watch_sounds", args219, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.record", args220, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"sound.start_recording", args221, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.play", args222, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"sound.beep", args223, 5, ARGS_NAMED, 0, 0, 3, 2},
  {"speech.say", args224, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"speech.voices", args225, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"sqlite.open", args226, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"database:exec", args227, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:query", args228, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:rows", args229, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:first", args230, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:value", args231, 2, ARGS_NAMED, 1, 1, 2, -1},
  {"database:transaction", args232, 1, ARGS_NAMED, 1, 1, 1, -1},
  {"storage.get", args233, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.set", args234, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.update", args235, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"storage.remove", args236, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"storage.keys", args237, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"storage.clear", args238, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"timers.start", args239, 6, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.at", args240, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"timers.pending", args241, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"timers.cancel", args242, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"timers.cancel_all", args243, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.on", args244, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"trigger.use", args245, 20, ARGS_NAMED, 0, 0, 2, 1},
  {"trigger.fire", args246, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.show", args247, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.push", args248, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.sheet", args249, 4, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.find", args250, 1, ARGS_NAMED, 0, 0, 1, -1},
  {"ui.alert", args251, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.confirm", args252, 3, ARGS_NAMED, 0, 0, 3, -1},
  {"ui.prompt", args253, 4, ARGS_NAMED, 0, 0, 4, -1},
  {"ui.share", args254, 5, ARGS_NAMED, 0, 0, 2, 1},
  {"ui.photo_picker", args255, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.file_picker", args256, 3, ARGS_NAMED, 0, 0, 1, 0},
  {"ui.after", args257, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"ui.every", args258, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"widget:add", args259, 1, ARGS_LIST, 1, 0, 1, -1},
  {"widget:insert", args260, 2, ARGS_NAMED, 1, 0, 2, -1},
  {"widget:remove", args261, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widget:draw", args262, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"vision.text", args263, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.classify", args264, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.faces", args265, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.animals", args266, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.bodies", args267, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.hands", args268, 2, ARGS_NAMED, 0, 0, 2, 1},
  {"vision.on", args269, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.wait_for", args270, 12, ARGS_NAMED, 0, 0, 3, 2},
  {"vision.watch", args271, 6, ARGS_NAMED, 0, 0, 3, 2},
  {"webserver.start", args272, 2, ARGS_NAMED, 0, 0, 2, -1},
  {"websocket.connect", args273, 7, ARGS_NAMED, 0, 0, 2, 1},
  {"websocket:send", args274, 2, ARGS_VALUE, 1, 0, 2, -1},
  {"websocket:receive", args275, 1, ARGS_NAMED, 1, 0, 1, -1},
  {"widgets.show", args276, 8, ARGS_NAMED, 0, 0, 2, 1},
  {"widgets.timeline", args277, 3, ARGS_NAMED, 0, 0, 2, 1},
  {"zip.create", args278, 3, ARGS_NAMED, 0, 1, 3, -1},
  {"zip.list", args279, 1, ARGS_NAMED, 0, 1, 1, -1},
  {"zip.read", args280, 2, ARGS_NAMED, 0, 1, 2, -1},
  {"zip.extract", args281, 3, ARGS_NAMED, 0, 1, 3, -1},
};
