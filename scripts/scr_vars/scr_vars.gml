/// ADAM - named variables (data block version 29): the Variables tab of the Logic page, the parts
/// of rules that use them, their Build warnings and the words the engine reads
///
/// proj.vars = up to VAR_MAX { name, start }. Rules hold a variable's place in that list, so a
/// rename needs nothing else; var_delete moves every reference (a rule's own variable becomes
/// VAR_GONE, never another one). In a rule: WHEN 25 has wvr / wcond / n, an IF line of kind 3 has
/// vr / cond / n, DO 47 add / 48 take / 49 set have vr / value, DO 50 random vr / value / to, and
/// a question (DO 46) vr = where its answer goes. The engine has them as v_var (var_set, var_cmp).
/// adf_reference.py writes the same.

#macro VAR_MAX 8                // engine.s VAR_MAX
#macro VAR_TOP 9999             // the biggest number (engine.s VAR_TOP); the smallest is 0
#macro VAR_NAME_LEN 12
#macro VAR_NONE -1              // no variable picked; for a question: the counter
#macro VAR_GONE -2              // the variable a rule used was deleted

/// A new variable
function var_new(_name)
{
    return { name : _name, start : 0 };
}

/// Is _k a variable of the project?
function var_ok(_k)
{
    return _k >= 0 && _k < array_length(proj.vars);
}

/// Variable _k's name for a sentence or a list
function var_name(_k)
{
    if (!var_ok(_k)) { return "(no variable)"; }
    if (string_trim(proj.vars[_k].name) == "") { return "variable " + string(_k + 1); }
    return proj.vars[_k].name;
}

/// The variable called _name (capitals do not matter), or -1
function var_find(_name)
{
    for (var i = 0; i < array_length(proj.vars); i++)
    {
        if (string_lower(string_trim(proj.vars[i].name)) == string_lower(_name)) { return i; }
    }
    return -1;
}

/// Adds a variable called _name (with a number after it when that is taken); returns its place,
/// or -1 when there are VAR_MAX already
function var_add(_name)
{
    if (array_length(proj.vars) >= VAR_MAX) { return -1; }
    var _n = _name;
    var _k = 2;
    while (var_find(_n) >= 0)
    {
        _n = _name + string(_k);
        _k += 1;
    }
    array_push(proj.vars, var_new(_n));
    return array_length(proj.vars) - 1;
}

/// Does DO action _act change a variable (47 add, 48 take, 49 set, 50 random)?
function do_is_var(_act)
{
    return _act >= 47 && _act <= 50;
}

/// Does DO line _d name a variable (also a question that answers into one)?
function do_names_var(_d)
{
    return do_is_var(_d.act) || (_d.act == 46 && _d.vr != VAR_NONE);
}

/// Does rule _r use a variable anywhere?
function rule_uses_vars(_r)
{
    if (_r.when == 25 || do_names_var(_r)) { return true; }
    for (var f = 0; f < array_length(_r.ifs); f++)
    {
        if (_r.ifs[f].kind == 3) { return true; }
    }
    for (var m = 0; m < array_length(_r.more); m++)
    {
        if (do_names_var(_r.more[m])) { return true; }
    }
    return false;
}

/// Does rule _r use variable _k?
function rule_uses_var(_r, _k)
{
    if (_r.when == 25 && _r.wvr == _k) { return true; }
    if (do_names_var(_r) && _r.vr == _k) { return true; }
    for (var f = 0; f < array_length(_r.ifs); f++)
    {
        if (_r.ifs[f].kind == 3 && _r.ifs[f].vr == _k) { return true; }
    }
    for (var m = 0; m < array_length(_r.more); m++)
    {
        if (do_names_var(_r.more[m]) && _r.more[m].vr == _k) { return true; }
    }
    return false;
}

/// How many rules use variable _k
function var_uses(_k)
{
    var _n = 0;
    for (var i = 0; i < array_length(proj.rules); i++)
    {
        if (rule_uses_var(proj.rules[i], _k)) { _n += 1; }
    }
    return _n;
}

/// How many HUD fields show variable _k
function var_hud_uses(_k)
{
    var _n = 0;
    for (var i = 0; i < array_length(proj.ui.fields); i++)
    {
        if (proj.ui.fields[i].type == UI_F_VAR && proj.ui.fields[i].vr == _k) { _n += 1; }
    }
    return _n;
}

/// The loader's part for the HUD (after ui_from_loaded and vars_fix): a field's variable that is
/// not there becomes VAR_GONE
function vars_fix_hud(_p)
{
    for (var i = 0; i < array_length(_p.ui.fields); i++)
    {
        var _f = _p.ui.fields[i];
        _f.vr = floor(_f.vr);
        if (_f.vr >= array_length(_p.vars) || _f.vr < VAR_NONE) { _f.vr = VAR_GONE; }
    }
}

/// Runs _func(struct, key) on every place a rule keeps a variable, used at the moment or not (a
/// DO line changed to something else keeps its variable, and must not come back as another one)
function vars_each_ref(_rules, _func)
{
    for (var i = 0; i < array_length(_rules); i++)
    {
        var _r = _rules[i];
        _func(_r, "wvr");
        _func(_r, "vr");
        for (var m = 0; m < array_length(_r.more); m++) { _func(_r.more[m], "vr"); }
        for (var f = 0; f < array_length(_r.ifs); f++) { _func(_r.ifs[f], "vr"); }
    }
}

/// Deletes variable _k: the rules and HUD fields that used it have none until another is picked
function var_delete(_k)
{
    undo_mark("vardel" + string(current_time));
    undo_list_break("vars", _k);
    array_delete(proj.vars, _k, 1);
    var_del_k = _k;
    vars_each_ref(proj.rules, function(_s, _key) { _s[$ _key] = item_ref_after_remove(_s[$ _key], var_del_k, VAR_GONE); });
    for (var i = 0; i < array_length(proj.ui.fields); i++)
    {
        proj.ui.fields[i].vr = item_ref_after_remove(proj.ui.fields[i].vr, _k, VAR_GONE);
    }
}

/// Asks first when rules or the HUD use variable _k
function var_delete_ask(_k)
{
    var _n = var_uses(_k);
    var _h = var_hud_uses(_k);
    if (_n == 0 && _h == 0)
    {
        var_delete(_k);
        return;
    }
    var _t = string(_n) + " rules use it. Those rules will say '(deleted)' and stay off the disk until you pick another variable in them. You can Undo this.";
    if (_n == 1) { _t = "1 rule uses it. That rule will say '(deleted)' and stay off the disk until you pick another variable in it. You can Undo this."; }
    if (_h > 0)
    {
        var _ht = "The HUD shows it (UI page): that field stays empty until you pick another variable for it.";
        if (_h > 1) { _ht = "The HUD shows it in " + string(_h) + " fields (UI page): they stay empty until you pick another variable for them."; }
        if (_n == 0) { _t = _ht + " You can Undo this."; }
        else { _t = _ht + " " + _t; }
    }
    confirm_open("Delete the variable " + var_name(_k) + "?", _t, "Delete", "Keep it", true, var_delete, _k);
}

/// The loader's part (project_from_loaded, after the rules): the variables made safe, then every
/// reference to one that is not there becomes VAR_GONE. Older files have none
function vars_fix(_p, _raw)
{
    var _out = [];
    var _rv = _raw[$ "vars"];
    if (is_array(_rv))
    {
        for (var i = 0; i < min(VAR_MAX, array_length(_rv)); i++)
        {
            var _v = var_new("variable" + string(i + 1));
            if (is_struct(_rv[i]))
            {
                if (is_string(_rv[i][$ "name"])) { _v.name = string_copy(_rv[i][$ "name"], 1, VAR_NAME_LEN); }
                if (is_numeric(_rv[i][$ "start"])) { _v.start = clamp(floor(_rv[i][$ "start"]), 0, VAR_TOP); }
            }
            array_push(_out, _v);
        }
    }
    _p.vars = _out;
    var_fix_n = array_length(_out);
    vars_each_ref(_p.rules, function(_s, _key)
    {
        var _v = _s[$ _key];
        if (!is_numeric(_v)) { _v = VAR_NONE; }
        _v = floor(_v);
        if (_v >= var_fix_n || _v < VAR_NONE) { _v = VAR_GONE; }
        _s[$ _key] = _v;
    });
    for (var r = 0; r < array_length(_p.rules); r++)
    {
        var _ru = _p.rules[r];
        if (!is_numeric(_ru.wcond)) { _ru.wcond = 1; }
        _ru.wcond = clamp(floor(_ru.wcond), 0, 5);
        if (!is_numeric(_ru.to)) { _ru.to = 6; }
        for (var m = 0; m < array_length(_ru.more); m++)
        {
            if (!is_numeric(_ru.more[m].to)) { _ru.more[m].to = 6; }
        }
    }
}

// ---------------------------------------------------------------------------
// On the disk
// ---------------------------------------------------------------------------

/// Why rule _r cannot go on the disk (its WHEN or an IF line has no variable), or ""
function rule_var_missing(_r)
{
    if (_r.when == 25 && !var_ok(_r.wvr)) { return "its WHEN"; }
    for (var f = 0; f < array_length(_r.ifs); f++)
    {
        if (_r.ifs[f].kind == 3 && !var_ok(_r.ifs[f].vr)) { return "an IF line"; }
    }
    return "";
}

/// Does DO line _d need a variable it does not have?
function do_var_missing(_d)
{
    return do_names_var(_d) && !var_ok(_d.vr);
}

/// A DO 47..50 line's 6 bytes (engine.s act_vadd .. act_vrnd): act, the variable, the number; a
/// random number is variable << 28 | from << 14 | to in one long
function var_do_line(_b, _d)
{
    be16(_b, _d.act);
    if (_d.act == 50)
    {
        var _lo = clamp(floor(min(_d.value, _d.to)), 0, VAR_TOP);
        var _hi = clamp(floor(max(_d.value, _d.to)), 0, VAR_TOP);
        be32(_b, (_d.vr << 28) | (_lo << 14) | _hi);
        return;
    }
    be16(_b, _d.vr);
    be16(_b, clamp(_d.value, 0, VAR_TOP));
}

/// Build page warnings about the variables of the _rules on the disk
function vars_warnings(_rules, _warn)
{
    var _set = array_create(VAR_MAX, false);
    var _read = array_create(VAR_MAX, false);
    var _hud = array_create(VAR_MAX, false);        // shown on the custom HUD
    for (var h = 0; h < array_length(proj.ui.fields) && proj.ui.on; h++)
    {
        var _hf = proj.ui.fields[h];
        if (_hf.type == UI_F_VAR && var_ok(_hf.vr) && _hf.row < proj.ui.rows) { _hud[_hf.vr] = true; }
    }
    for (var r = 0; r < array_length(_rules); r++)
    {
        var _ru = _rules[r];
        if (_ru.when == 25)
        {
            _read[_ru.wvr] = true;
            var _w = var_cond_problem(_ru.wcond, _ru.n);
            var _wh = "' never fires: ";
            if (_ru.wcond == 1 || _ru.wcond == 4) { _wh = "' only fires once, when a new game starts: "; }      // always true
            if (_w != "") { array_push(_warn, "WHEN '" + var_name(_ru.wvr) + " becomes " + var_becomes_text(_ru.wcond, _ru.n) + _wh + _w + "."); }
        }
        for (var f = 0; f < array_length(_ru.ifs); f++)
        {
            var _fl = _ru.ifs[f];
            if (_fl.kind != 3) { continue; }
            _read[_fl.vr] = true;
            var _q = var_cond_problem(_fl.cond, _fl.n);
            if (_q != "") { array_push(_warn, "IF '" + var_name(_fl.vr) + " " + var_cond_text(_fl.cond, _fl.n) + "' makes no difference: " + _q + "."); }
        }
        for (var m = -1; m < array_length(_ru.more); m++)
        {
            var _d = _ru;
            if (m >= 0) { _d = _ru.more[m]; }
            if (!do_names_var(_d)) { continue; }
            _set[_d.vr] = true;
            if (_d.act == 46) { continue; }
            var _big = (_d.value < 0 || _d.value > VAR_TOP);
            if (_d.act == 50 && (_d.to < 0 || _d.to > VAR_TOP)) { _big = true; }
            if (_big) { array_push(_warn, "A rule gives '" + var_name(_d.vr) + "' a number outside 0 to " + string(VAR_TOP) + " - it stops there."); }
            if (_d.act == 50 && _d.value > _d.to) { array_push(_warn, "A random number for '" + var_name(_d.vr) + "' goes from " + string(_d.value) + " down to " + string(_d.to) + " - it is taken the other way round."); }
        }
    }
    for (var k = 0; k < array_length(proj.vars); k++)
    {
        if (_set[k] && !_read[k] && !_hud[k]) { array_push(_warn, "The variable '" + var_name(k) + "' is changed by rules, but no rule looks at it (an IF line, or WHEN 'A variable becomes')."); }
        if (_read[k] && !_set[k]) { array_push(_warn, "The variable '" + var_name(k) + "' is looked at by rules, but none changes it - it stays at " + string(proj.vars[k].start) + "."); }
        else if (_hud[k] && !_set[k]) { array_push(_warn, "The HUD shows the variable '" + var_name(k) + "', but no rule changes it - it stays at " + string(proj.vars[k].start) + "."); }
        for (var j = 0; j < k; j++)
        {
            if ((_set[k] || _read[k]) && string_lower(var_name(j)) == string_lower(var_name(k))) { array_push(_warn, "Two variables are called '" + var_name(k) + "' - rename one, so you can tell them apart in rules."); }
        }
    }
}

/// "is at least 10"
function var_cond_text(_cond, _n)
{
    return global.VAR_CMP_NAMES[clamp(_cond, 0, 5)] + " " + string(_n);
}

/// "at least 10", for 'becomes ...'
function var_becomes_text(_cond, _n)
{
    if (_cond == 0) { return string(_n); }
    return global.VAR_BECOMES_NAMES[clamp(_cond, 0, 5)] + " " + string(_n);
}

/// Why comparing with _n the way _cond says is always the same, or ""
function var_cond_problem(_cond, _n)
{
    if (_n < 0 || _n > VAR_TOP) { return "a variable only goes from 0 to " + string(VAR_TOP); }
    if (_cond == 1 && _n == 0) { return "a variable is always at least 0"; }
    if (_cond == 2 && _n == 0) { return "a variable is never below 0"; }
    if (_cond == 4 && _n == VAR_TOP) { return "a variable is always at most " + string(VAR_TOP); }
    if (_cond == 5 && _n == VAR_TOP) { return "a variable is never more than " + string(VAR_TOP); }
    return "";
}

// ---------------------------------------------------------------------------
// Rule cards
// ---------------------------------------------------------------------------

/// A drop-down of the variables for _s[$ _key], with '+ New variable' at the end. _counter: a
/// question's list, which starts with the counter
function var_pick(_s, _key, _tag, _x, _y, _w, _help, _counter)
{
    var _names = [];
    var _vals = [];
    var _cur = _s[$ _key];
    if (_counter)
    {
        array_push(_names, "The counter");
        array_push(_vals, VAR_NONE);
    }
    else if (_cur == VAR_NONE)
    {
        array_push(_names, "(pick one)");
        array_push(_vals, VAR_NONE);
    }
    if (_cur == VAR_GONE)
    {
        array_push(_names, "(deleted)");
        array_push(_vals, VAR_GONE);
    }
    for (var i = 0; i < array_length(proj.vars); i++)
    {
        array_push(_names, var_name(i));
        array_push(_vals, i);
    }
    if (array_length(proj.vars) < VAR_MAX)
    {
        array_push(_names, "+ New variable");
        array_push(_vals, VAR_MAX);
    }
    var _i = 0;
    for (var k = 0; k < array_length(_vals); k++)
    {
        if (_vals[k] == _cur) { _i = k; }
    }
    var _clicked = (ui_popup_result_id == _tag);        // picked from the list, not with the wheel
    var _new = _vals[clamp(ui_dropdown(_tag, _x, _y, _w, 30, _names, _i, _help), 0, array_length(_vals) - 1)];
    if (_new == VAR_MAX)
    {
        if (!_clicked) { return; }
        undo_mark(_tag + "new");
        _new = var_add("variable" + string(array_length(proj.vars) + 1));
        _s[$ _key] = _new;
        toast("Made '" + var_name(_new) + "' - name it on the Variables tab", 0);
        return;
    }
    set_val(_s, _key, _new, _tag);
    if (_s[$ _key] == VAR_GONE) { ui_rrect_line(_x, _y, _x + _w, _y + 30, 9, global.TH.warn, 0.9, 1); }
}

/// The variable for something just added to a rule: _cur when it is one, else the first, made
/// when there is none (the caller has marked the undo step)
function var_default(_cur)
{
    if (var_ok(_cur)) { return _cur; }
    if (array_length(proj.vars) > 0) { return 0; }
    return var_add("variable1");
}

/// The variable a new question answers into: 'choice', made when needed (the counter when there
/// is no room for it)
function var_choice()
{
    var _k = var_find("choice");
    if (_k < 0) { _k = var_add("choice"); }
    if (_k < 0) { return VAR_NONE; }
    return _k;
}

/// A DO line just changed to _d.act by hand: a variable and numbers to start from
function var_do_picked(_d)
{
    if (_d.act == 46)
    {
        if (!var_ok(_d.vr)) { _d.vr = var_choice(); }
        return;
    }
    if (!do_is_var(_d.act)) { return; }
    _d.vr = var_default(_d.vr);
    _d.value = 1;
    if (_d.act == 49) { _d.value = 0; }
    if (_d.act == 50) { _d.to = 6; }
}

/// The rest of a DO 47..50 row after its drop-down (logic_do_row)
function var_do_row(_d, _rid, _dx, _dy, _xr)
{
    var _x = _dx;
    var _w = 140;
    if (_d.act == 50) { _w = 124; }
    var_pick(_d, "vr", _rid + "_vr", _x, _dy, _w, "Which variable|A number with a name. It keeps its value from level to level and when a life is lost, and goes back to its start value when a new game starts. Make and name them on the Variables tab.", false);
    _x += _w + 8;
    if (_d.act == 50)
    {
        _x = logic_word(_x, _dy, "from");
        set_val(_d, "value", ui_stepper(_rid + "_vfrom", _x, _dy, 94, clamp(_d.value, 0, VAR_TOP), 0, VAR_TOP, "From|The smallest number it can be. 1 to 6 is a dice. Hold Shift for steps of 10."), _rid + "vfrom");
        _x = logic_word(_x + 100, _dy, "to");
        set_val(_d, "to", ui_stepper(_rid + "_vto", _x, _dy, 94, clamp(_d.to, 0, VAR_TOP), 0, VAR_TOP, "To|The biggest number it can be. Rules below this one can then branch on it with IF lines, at the same moment."), _rid + "vto");
        return;
    }
    var _word = "add";
    var _help = "How many|Added to the variable. It stops at " + string(VAR_TOP) + ". Hold Shift for steps of 10.";
    if (_d.act == 48)
    {
        _word = "take";
        _help = "How many|Taken from the variable. It stops at 0. Rules below this one see what is left, so a 'not enough' rule belongs above it. Hold Shift for steps of 10.";
    }
    if (_d.act == 49)
    {
        _word = "to";
        _help = "To what|The variable becomes this. Hold Shift for steps of 10.";
    }
    _x = logic_word(_x, _dy, _word);
    set_val(_d, "value", ui_stepper(_rid + "_vn", _x, _dy, 120, clamp(_d.value, 0, VAR_TOP), 0, VAR_TOP, _help), _rid + "vn");
}

/// The rest of a WHEN 25 row (logic_rule_card)
function var_when_row(_r, _rid, _wx, _wy)
{
    var _x = _wx;
    var_pick(_r, "wvr", _rid + "_wvr", _x, _wy, 128, "Which variable|Fires once, at the moment this turns true, whatever changed the variable, and again only after it has been false. The IF lines are looked at in that moment only: if one says no, the chance is gone until this has been false again. A start value that is true already counts once when a new game starts, but a new level does not start it again.", false);
    _x = logic_word(_x + 136, _wy, "becomes");
    set_val(_r, "wcond", ui_dropdown(_rid + "_wcond", _x, _wy, 138, 30, global.VAR_BECOMES_NAMES, _r.wcond, "How|Exactly: this number. At least: this or more. Below: less than this. Not: anything else. At most: this or less. More than: more than this."), _rid + "wcond");
    set_val(_r, "n", ui_stepper(_rid + "_wn", _x + 146, _wy, 98, clamp(_r.n, 0, VAR_TOP), 0, VAR_TOP, "Number|0 to " + string(VAR_TOP) + ". Hold Shift for steps of 10."), _rid + "n");
}

/// The rest of an IF line of kind 3 (logic_if_row)
function var_if_row(_f, _rid, _dx, _y)
{
    var _x = _dx;
    var_pick(_f, "vr", _rid + "_vr", _x, _y, 140, "Which variable|The rule only fires when this is true. It looks at the variable as it is now: a rule higher up the list that has just changed it counts. (The counter is different: it is seen as it was when the frame started.)", false);
    _x += 148;
    set_val(_f, "cond", ui_dropdown(_rid + "_vc", _x, _y, 130, 30, global.VAR_CMP_NAMES, clamp(_f.cond, 0, 5), "How|Is: exactly this. Is at least: this or more. Is below: less than this. Is not: anything else. Is at most: this or less. Is more than: more than this."), _rid + "vc");
    _x += 138;
    set_val(_f, "n", ui_stepper(_rid + "_vn", _x, _y, 120, clamp(_f.n, 0, VAR_TOP), 0, VAR_TOP, "Number|0 to " + string(VAR_TOP) + ". After a question it is the answer picked: 1, 2, 3 or 4. 'Not enough' rules (IF gold is below 50) go above the rule that takes the gold: below it they would see what is left. Hold Shift for steps of 10."), _rid + "vn");
}

/// What a DO 47..50 line does, as words
function var_do_phrase(_d)
{
    var _v = var_name(_d.vr);
    switch (_d.act)
    {
        case 47: return "add " + string(_d.value) + " to " + _v;
        case 48: return "take " + string(_d.value) + " from " + _v;
        case 49: return "set " + _v + " to " + string(_d.value);
        case 50: return "set " + _v + " to a random number from " + string(min(_d.value, _d.to)) + " to " + string(max(_d.value, _d.to));
    }
    return "?";
}

// ---------------------------------------------------------------------------
// The Variables tab
// ---------------------------------------------------------------------------

/// The state of the tab, and what var_delete / vars_fix hand to their functions (obj_app Create)
function vars_init()
{
    var_del_k = -1;
    var_fix_n = 0;
    var_test_on = false;        // dev: -adam_vartest
    var_test_hud = false;       // -adam_vartest 2: hud_test_steps
    var_test_find = false;      // -adam_vartest 3: find_test_steps
    var_test_spr = false;       // -adam_vartest 4: spr16_test_steps
    var_test_btn = false;       // -adam_vartest 5: btn2_test_steps
    var_test_shake = false;     // -adam_vartest 6: shake_test_steps
    var_test_palimp = false;    // -adam_vartest 11: palimp_test_steps
    var_test_keephud = false;   // -adam_vartest 10: hudkeep_test_steps
    var_test_cyc = false;       // -adam_vartest 9: cyc_test_steps
    var_test_hi = false;        // -adam_vartest 8: hi_test_steps
    var_test_pause = false;     // -adam_vartest 7: pause_test_steps
    var_test_i = 0;
    var_test_t = 0;
    var_test_late = 0;
    var_test_out = [];
    var_test_file = "";
    var_test_keep = "";
    var_test_rects = ds_map_create();   // where the controls were last frame (ui_rects is empty when a frame begins)
}

/// The list: a row for each variable
function logic_vars_draw(_x1, _y1, _x2, _y2)
{
    var _n = array_length(proj.vars);
    ui_text(_x1 + 316, _y1 + 15, ui_text_fit(string(_n) + " of " + string(VAR_MAX) + " variables", global.f_small, _x2 - 170 - _x1 - 316), global.TH.text_faint, fa_left, fa_top, global.f_small, 1);
    if (ui_button("var_add", _x2 - 166, _y1 + 8, 152, 30, "+ Add variable", "Add variable|A new number for your rules to remember: gold, lives saved, which door is open, what somebody answered. Up to " + string(VAR_MAX) + ".", BTN_ACCENT))
    {
        if (_n < VAR_MAX)
        {
            undo_mark("varadd" + string(current_time));
            var_add("variable" + string(_n + 1));
        }
        else { toast(string(VAR_MAX) + " variables is the limit", 1); }
    }
    _n = array_length(proj.vars);
    var _lx = _x1 + 14;
    var _cw = _x2 - 14 - _lx;
    var _y = _y1 + 60;
    if (_n == 0)
    {
        ui_text_wrap(_lx + 20, _y, "No variables yet. A variable is a number with a name that your rules can change and look at. Press '+ Add variable', or add a question to a rule: it makes one called 'choice' for the answer.", global.TH.text_dim, _cw - 40, global.f_body, 1);
        return;
    }
    var _del = -1;
    for (var i = 0; i < _n; i++)
    {
        var _v = proj.vars[i];
        var _id = "var_" + string(i);
        ui_rrect(_lx, _y, _lx + _cw, _y + 50, 12, global.TH.btn_top, global.TH.panel_bot, 0.9);
        ui_rrect_line(_lx, _y, _lx + _cw, _y + 50, 12, global.TH.panel_edge, 0.6, 1);
        var _wx = logic_word(_lx + 16, _y + 10, "Name");
        set_val(_v, "name", ui_textfield(_id + "_name", _wx, _y + 10, 150, 30, _v.name, VAR_NAME_LEN, "Name|Up to " + string(VAR_NAME_LEN) + " letters. Rename it whenever you like: the rules that use it follow."), _id + "name");
        _wx = logic_word(_wx + 164, _y + 10, "starts at");
        set_val(_v, "start", ui_stepper(_id + "_start", _wx, _y + 10, 130, _v.start, 0, VAR_TOP, "Start value|What it is when a new game starts, 0 to " + string(VAR_TOP) + ". Hold Shift for steps of 10."), _id + "start");
        var _u = var_uses(i);
        var _ut = "used by " + string(_u) + " rules";
        if (_u == 1) { _ut = "used by 1 rule"; }
        var _uh = var_hud_uses(i);
        if (_u == 0)
        {
            _ut = "not used yet";
            if (_uh > 0) { _ut = "on the HUD"; }
        }
        else if (_uh > 0) { _ut += ", on the HUD"; }
        ui_text(_wx + 146, _y + 25, ui_text_fit(_ut, global.f_small, _lx + _cw - 52 - _wx - 146), global.TH.text_faint, fa_left, fa_middle, global.f_small, 1);
        if (ui_button(_id + "_del", _lx + _cw - 40, _y + 10, 30, 30, "X", "Delete variable|Takes it off the list. It asks first when rules or the HUD use it; those then need another variable. You can Undo this.", BTN_DANGER)) { _del = i; }
        _y += 58;
    }
    if (_del >= 0) { var_delete_ask(_del); }
}

/// The panel beside it: what they are for
function logic_vars_help_draw(_px, _y1, _x2, _y2)
{
    var _tw = _x2 - _px - 40;
    ui_panel(_px, _y1, _x2, _y2, "Variables");
    var _parts = [
        "A variable keeps its number for the whole game: from level to level, and when a life is lost. A new game sets every one back to its start value.",
        "The counter ('Add one to the counter') is different: it starts again at 0 on each level.",
        "Change one: DO 'Add to a variable', 'Take from a variable', 'Set a variable', 'Set a variable to a random number'. They stay between 0 and " + string(VAR_TOP) + ".",
        "Look at one: an IF line ('IF gold is at least 10'), or WHEN 'A variable becomes' - once, when it turns true (also when a new game starts with it true). Its IF lines must be true at that moment: if one is not, the chance is gone until the variable has been something else again. A question sets its variable back to 0 first, so each answer is a new chance.",
        "Rules run from the top down, and one lower down sees what one above it has just changed: roll a dice in one rule, then branch on it in the next ones. In a shop, the 'not enough gold' rule goes above the rule that takes the gold, and both set the answer back to 0 (quick recipe 'A shop'). To make each press of fire do the next thing in a list, use the counter."
    ];
    var _y = _y1 + 56;
    for (var i = 0; i < array_length(_parts); i++)
    {
        ui_text_wrap(_px + 20, _y, _parts[i], global.TH.text_dim, _tw, global.f_small, 1);
        draw_set_font(global.f_small);
        _y += ceil(ui_sh_ext(_parts[i], _tw)) + 14;
    }
}

// ---------------------------------------------------------------------------
// Dev: -adam_shots in.adam outdir -adam_vartest works the real controls with a made-up mouse
// (add, name, start value, rule cards, delete, undo, redo) and writes outdir/vartest.txt.
// in.adam has no variables; its rule 1 is 'WHEN the fire button is pressed, DO add to score'.
// ---------------------------------------------------------------------------

/// The steps: ["click", id] | ["pick", id, text of the option] | ["type", text] |
/// ["do", function] | ["check", what, function]
function var_test_steps()
{
    return [
        ["click", "logic_tab_vars"],
        ["check", "the Variables tab opens", function() { return logic_tab == 2; }],
        ["click", "var_add"],
        ["click", "var_add"],
        ["check", "two variables added", function() { return array_length(proj.vars) == 2 && proj.vars[1].name == "variable2"; }],
        ["click", "var_0_name"],
        ["type", "gold"],
        ["click", "var_1_start_p"],
        ["click", "var_1_start_p"],
        ["check", "renamed, start value 2", function() { return proj.vars[0].name == "gold" && proj.vars[1].start == 2; }],
        ["click", "logic_tab_rules"],
        ["pick", "rule_0_act", "Add to a variable"],
        ["check", "DO add: gold, 1", function() { return proj.rules[0].act == 47 && proj.rules[0].vr == 0 && proj.rules[0].value == 1; }],
        ["pick", "rule_0_vr", "variable2"],
        ["click", "rule_0_vn_p"],
        ["check", "DO add: variable2, 2", function() { return proj.rules[0].vr == 1 && proj.rules[0].value == 2; }],
        ["check", "sentence", function() { return string_pos("add 2 to variable2", logic_sentence(proj.rules[0])) > 0; }],
        ["pick", "rule_0_when", "A variable becomes"],
        ["pick", "rule_0_wcond", "more than"],
        ["check", "WHEN gold becomes more than", function() { return proj.rules[0].when == 25 && proj.rules[0].wvr == 0 && proj.rules[0].wcond == 5; }],
        ["click", "rule_0_addif"],
        ["pick", "rule_0_if0_kind", "A variable"],
        ["pick", "rule_0_if0_vr", "variable2"],
        ["pick", "rule_0_if0_vc", "is not"],
        ["check", "IF variable2 is not 0", function() { return proj.rules[0].ifs[0].kind == 3 && proj.rules[0].ifs[0].vr == 1 && proj.rules[0].ifs[0].cond == 3; }],
        ["click", "rule_0_anddo"],
        ["pick", "rule_0_m0_act", "Ask a question"],
        ["check", "a question makes 'choice'", function() { return array_length(proj.vars) == 3 && proj.vars[2].name == "choice" && proj.rules[0].more[0].vr == 2; }],
        ["pick", "rule_0_m0_vr", "The counter"],
        ["check", "a question into the counter", function() { return proj.rules[0].more[0].vr == VAR_NONE; }],
        ["pick", "rule_0_m0_vr", "+ New variable"],
        ["check", "+ New variable makes and picks one", function() { return array_length(proj.vars) == 4 && proj.rules[0].more[0].vr == 3; }],
        ["pick", "rule_0_m0_vr", "choice"],
        ["click", "rule_0_anddo"],
        ["pick", "rule_0_m1_act", "Set a variable to a random number"],
        ["click", "rule_0_m1_vto_p"],
        ["check", "DO random 1 to 7", function() { var _d = proj.rules[0].more[1]; return _d.act == 50 && _d.value == 1 && _d.to == 7; }],
        ["click", "logic_tab_vars"],
        ["click", "var_0_name"],
        ["type", "coins"],
        ["check", "a rename: the rules follow", function() { return string_pos("When coins becomes more than", logic_sentence(proj.rules[0])) > 0; }],
        ["click", "var_1_del"],
        ["check", "a used one asks first", function() { return confirm_active && array_length(proj.vars) == 4; }],
        ["click", "confirm_no"],
        ["check", "'Keep it' keeps it", function() { return !confirm_active && array_length(proj.vars) == 4 && proj.rules[0].vr == 1; }],
        ["click", "var_1_del"],
        ["click", "confirm_yes"],
        ["check", "deleted: its rule parts have none", function() { return array_length(proj.vars) == 3 && proj.rules[0].vr == VAR_GONE && proj.rules[0].ifs[0].vr == VAR_GONE; }],
        ["check", "the others still name the same variables", function() { return var_name(proj.rules[0].wvr) == "coins" && var_name(proj.rules[0].more[0].vr) == "choice"; }],
        ["check", "Build leaves the rule out and says so", function() { return var_test_warned("deleted"); }],
        ["do", function() { undo_do(); }],
        ["check", "Undo: the variable and its uses are back", function() { return array_length(proj.vars) == 4 && proj.vars[1].start == 2 && proj.rules[0].vr == 1 && proj.rules[0].ifs[0].vr == 1 && var_name(proj.rules[0].more[0].vr) == "choice"; }],
        ["do", function() { redo_do(); }],
        ["check", "Redo", function() { return array_length(proj.vars) == 3 && proj.rules[0].vr == VAR_GONE; }],
        ["do", function() { undo_do(); }],
        ["click", "var_3_del"],
        ["check", "an unused one goes without asking", function() { return !confirm_active && array_length(proj.vars) == 3; }],
        ["do", function() { var_test_keep = project_to_json(proj); proj = project_from_loaded(project_unpack(json_parse(var_test_keep))); project_after_change(); }],
        ["check", "save and load keep everything", function() { return project_to_json(proj) == var_test_keep; }],
        ["do", function() { repeat (9) { var_add("many"); } }],
        ["check", "never more than 8, no two names alike", function() { return array_length(proj.vars) == VAR_MAX && var_find("many2") == 4; }]
    ];
}

/// The steps of -adam_vartest 2: HUD fields that show a variable or a boss, and an actor as a boss
/// (the same project; it starts on the UI page)
function hud_test_steps()
{
    return [
        ["do", function() { var_add("gold"); proj.health = 8; }],
        ["click", "ui_on"],
        ["check", "custom HUD on", function() { return proj.ui.on; }],
        ["pick", "ui_add", "Variable"],
        ["check", "a Variable field shows the first variable", function() { var _f = hud_test_last(); return _f.type == UI_F_VAR && _f.vr == 0 && array_length(proj.vars) == 1; }],
        ["pick", "ui_fvar", "+ New variable"],
        ["check", "+ New variable makes and picks one", function() { return array_length(proj.vars) == 2 && hud_test_last().vr == 1; }],
        ["do", function() { undo_do(); }],
        ["check", "Undo takes the variable away too", function() { return array_length(proj.vars) == 1 && hud_test_last().vr == 0; }],
        ["do", function() { redo_do(); }],
        ["check", "Redo", function() { return array_length(proj.vars) == 2 && hud_test_last().vr == 1; }],
        ["click", "ui_fbar"],
        ["click", "ui_fbarw_p"],
        ["click", "ui_fbarfull_p"],
        ["check", "a bar, 11 columns, full at 101", function() { var _f = hud_test_last(); return ui_field_is_bar(_f) && _f.bar_w == 11 && _f.bar_full == 101; }],
        ["do", function() { undo_do(); }],
        ["check", "Undo the full value", function() { return hud_test_last().bar_full == 100; }],
        ["do", function() { redo_do(); }],
        ["do", function() { proj.vars[1].name = "mana"; }],
        ["check", "a rename: the field follows", function() { return var_name(hud_test_last().vr) == "mana"; }],
        ["check", "Build says no rule changes it", function() { return var_test_warned("shows the variable 'mana'"); }],
        ["pick", "ui_add", "Health"],
        ["click", "ui_fbar"],
        ["check", "health as a bar, full at what a life starts with", function() { return ui_field_is_bar(hud_test_last()) && ui_bar_full(hud_test_last()) == 8; }],
        ["do", function() { var_delete_ask(1); }],
        ["check", "deleting a variable names the HUD", function() { return confirm_active && string_pos("The HUD shows it", confirm_body) > 0; }],
        ["click", "confirm_yes"],
        ["check", "the field is empty, not another variable", function() { var _f = proj.ui.fields[array_length(proj.ui.fields) - 2]; return array_length(proj.vars) == 1 && _f.vr == VAR_GONE && ui_field_text(_f) == "nothing - pick a variable"; }],
        ["check", "Build says so", function() { return var_test_warned("has no variable"); }],
        ["do", function() { undo_do(); }],
        ["check", "Undo brings both back", function() { return array_length(proj.vars) == 2 && proj.ui.fields[array_length(proj.ui.fields) - 2].vr == 1; }],
        ["do", function() { var_delete(0); }],
        ["check", "another one deleted: it still shows mana", function() { return var_name(proj.ui.fields[array_length(proj.ui.fields) - 2].vr) == "mana"; }],
        ["pick", "ui_add", "Boss bar"],
        ["check", "a Boss bar field", function() { return hud_test_last().type == UI_F_BOSS; }],
        ["check", "Build: no actor is a boss", function() { return var_test_warned("no actor is a boss"); }],
        ["click", "ui_del"],
        ["do", function() { shot_pages[0].ws = WS_ACTORS; sel_actor = 1; }],
        ["click", "act_boss"],
        ["check", "the actor is a boss", function() { return actor_is_boss(proj.actors[1]); }],
        ["check", "Build: one hit, no rule for it, no field", function() { return var_test_warned("goes down with one hit") && var_test_warned("is worn down") && var_test_warned("no Boss bar field"); }],
        ["click", "act_bossname"],
        ["type", "Big Hop"],
        ["pick", "act_bosssong", "1: " + logic_song_name(0)],
        ["check", "its name and music", function() { return boss_bar_name(proj.actors[1]) == "BIG HOP" && proj.actors[1].boss_song == 0; }],
        ["click", "act_bossfield"],
        ["check", "the button puts the field where there is room", function() { var _f = hud_test_last(); return _f.type == UI_F_BOSS && _f.row < proj.ui.rows && _f.col + ui_field_cols(_f) <= 40; }],
        ["click", "act_hits_p"],
        ["check", "two hits: no warning about that", function() { return proj.actors[1].hits == 2 && !var_test_warned("goes down with one hit"); }],
        ["do", function() { var_test_keep = project_to_json(proj); proj = project_from_loaded(project_unpack(json_parse(var_test_keep))); project_after_change(); }],
        ["check", "save and load keep everything", function() { return project_to_json(proj) == var_test_keep; }],
        ["do", function() { undo_do(); undo_do(); undo_do(); undo_do(); undo_do(); }],
        ["check", "Undo back to no boss", function() { return !proj.actors[1].boss; }],
        ["do", function() { redo_do(); redo_do(); redo_do(); redo_do(); redo_do(); }],
        ["check", "Redo", function() { return project_to_json(proj) == var_test_keep; }],
        ["do", function() { music_song_delete(0); }],
        ["check", "its song deleted: the music plays on", function() { return proj.actors[1].boss_song == -1; }],
        ["do", function() { shot_pages[0].ws = WS_UI; }]
    ];
}

/// The steps of -adam_vartest 3: the Feature Finder, undo on one page after a deletion on another,
/// the caret of a text box and the shop recipe (the same project; it starts on the Logic page)
function find_test_steps()
{
    return [
        ["click", "top_find"],
        ["check", "Find opens", function() { return find_open && array_length(find_res) == ADAM_FIND_MAX; }],
        ["type", "boss"],
        ["check", "boss: the boss settings come first", function() { return find_res[0].ws == WS_ACTORS && find_test_has("This is a boss") && find_test_has("Boss bar on the HUD"); }],
        ["do", function() { find_q = "ask"; find_refresh(); }],
        ["check", "ask: Ask a question", function() { return find_res[0].name == "Ask a question"; }],
        ["do", function() { find_q = "dice"; find_refresh(); }],
        ["check", "dice: a random number", function() { return find_test_has("Set a variable to a random number"); }],
        ["do", function() { var_add("Question"); find_q = "question"; find_refresh(); }],
        ["check", "an exact name of your own before 'Ask a question'", function() { return find_res[0].title == "Variable: Question" && find_res[1].name == "Ask a question"; }],
        ["do", function() { find_q = "gmhntr"; find_refresh(); }],
        ["check", "scattered letters only when nothing else answers", function() { return find_test_has("Gem Hunter"); }],
        ["do", function() { var_delete(0); sel_actor = 0; find_q = "this is a boss"; find_refresh(); shot_pages[0].ws = WS_ACTORS; find_jump(find_res[0]); }],
        ["check", "the boss setting: an actor that can be one", function() { return !find_open && ws == WS_ACTORS && sel_actor > 0 && find_hl_id == "act_boss"; }],
        ["do", function() { undo_clear_all(); proj.vars = [var_new("gold"), var_new("keys")]; proj.rules[0].act = 47; proj.rules[0].vr = 1; proj.ui.on = true; shot_pages[0].ws = WS_UI; }],
        ["pick", "ui_add", "Variable"],
        ["do", function() { ws = WS_LOGIC; var_delete(0); ws = WS_UI; undo_do(); }],
        ["check", "UI page undo after a deletion on the Logic page: the rule keeps its variable", function() { return array_length(proj.vars) == 2 && var_name(proj.rules[0].vr) == "keys"; }],
        ["do", function() { redo_do(); }],
        ["check", "Redo", function() { return array_length(proj.vars) == 1 && var_name(proj.rules[0].vr) == "keys" && hud_test_last().vr == VAR_GONE; }],
        ["do", function() { undo_do(); ws = WS_LOGIC; undo_mark("t"); proj.rules[0].value = 7; ws = WS_UI; undo_mark("t2"); proj.ui.rows = 3; undo_do(); }],
        ["check", "undo on one page leaves what was done on another", function() { return proj.rules[0].value == 7 && proj.ui.rows != 3; }],
        ["do", function() { undo_clear_all(); proj.songs = [song_new("one"), song_new("two")]; proj.actors[1].role = 5; ws = WS_ACTORS; undo_mark("t3"); proj.actors[1].boss = true; proj.actors[1].boss_song = 1; undo_mark("t4"); proj.actors[1].boss_name = "x"; ws = WS_MUSIC; undo_mark_full("t5"); music_song_delete(0); ws = WS_ACTORS; undo_do(); ws = WS_UI; }],
        ["check", "Actors undo after a song was deleted: the boss keeps its music", function() { return logic_song_name(proj.actors[1].boss_song) == "two"; }],
        ["do", function() { shot_pages[0].ws = WS_LOGIC; logic_tab = 0; undo_clear_all(); proj.rules = []; proj.vars = []; }],
        ["click", "logic_tpl_6"],
        ["check", "a shop: 'not enough' above paying, both set the answer back", function() { return array_length(proj.rules) == 3 && proj.rules[0].act == 46 && proj.rules[1].ifs[1].cond == 2 && proj.rules[2].act == 48 && rule_has_act(proj.rules[1], 49) && rule_has_act(proj.rules[2], 49); }],
        ["do", function() { dialog_edit_open(proj.rules[0]); ui_focus = "dlg_text"; ui_tf_id = "dlg_text"; ui_tf_seen = ui_frame_no; ui_text_caret("A new life for 50 gold?", 10); }],
        ["do", function() { ui_text_put(" or two", DLG_TEXT_MAX); }],
        ["do", function() { }],
        ["check", "typing in the middle of a message", function() { return proj.rules[0].text == "A new life or two for 50 gold?"; }],
        ["do", function() { dlg_active = false; dlg_line = undefined; ui_focus = ""; }]
    ];
}

/// Is flag _bit (H_FLAGS, low byte: 32 pause, 64 high scores) on in the disk _p makes?
function flag_on_disk(_p, _bit)
{
    var _r = adam_data_block(_p);
    var _on = ((buffer_peek(_r.buf, 7, buffer_u8) & _bit) != 0);
    buffer_delete(_r.buf);
    return _on;
}

/// The steps of -adam_vartest 11: 'Import palette...' (in.adam: a file with 16 colours; needs the
/// pal_* files beside the .exe, 5 colours each: black, white, red, $00FF88, $0000AA)
function palimp_test_steps()
{
    return [
        ["do", function() { var_test_keep = json_stringify(proj.pixels); }],
        ["check", "JASC .pal", function() { return palimp_test_file("pal_jasc.pal"); }],
        ["check", "GIMP .gpl", function() { return palimp_test_file("pal_gimp.gpl"); }],
        ["check", "Lospec .hex", function() { return palimp_test_file("pal_lospec.hex"); }],
        ["check", "Paint.NET .txt", function() { return palimp_test_file("pal_pdn.txt"); }],
        ["check", "VICE .vpl", function() { return palimp_test_file("pal_vice.vpl"); }],
        ["check", "RIFF .pal", function() { return palimp_test_file("pal_riff.pal"); }],
        ["check", "raw .pal, padded to 256", function() { return palimp_test_file("pal_raw.pal"); }],
        ["check", "raw VGA .pal", function() { var _r = palette_file_read("pal_vga.pal", 16); return array_length(_r.cols) == 5 && _r.cols[1] == 0xffffff && _r.cols[3] == 0x00ff8a; }],
        ["check", "Adobe .act", function() { return palimp_test_file("pal_adobe.act"); }],
        ["check", "PNG with a palette", function() { return palimp_test_file("pal_ix.png"); }],
        ["check", "true-colour PNG of swatches", function() { return palimp_test_file("pal_rgb.png"); }],
        ["check", "IFF with only a palette", function() { return palimp_test_file("pal_cmap.iff"); }],
        ["check", "an IFF picture (4-bit colours) reads as before", function() { var _r = iff_read("pal_pic.iff"); return _r.err == "" && array_equals(_r.pal, [0x000000, 0xff8800]) && array_equals(_r.idx, [1, 0, 1, 0, 0, 0, 0, 1]); }],
        ["check", "grey PNG: its two greys", function() { var _r = palette_file_read("pal_grey.png", 16); return _r.err == "" && array_equals(_r.cols, [0x000000, 0x888888]); }],
        ["check", "32 colours in a .pal: the first 16", function() { var _r = palette_file_read("pal_32.pal", 16); return _r.cut == 1 && array_length(_r.cols) == 16 && _r.cols[15] == 0x0f0f0f; }],
        ["check", "a photo: the best 16", function() { var _r = palette_file_read("pal_photo.png", 16); return _r.cut == 2 && array_length(_r.cols) == 16; }],
        ["check", "not a palette, no file: said so", function() { return palette_file_read("pal_bad.pal", 16).err != "" && palette_file_read("pal_none.pal", 16).err != ""; }],
        ["check", "a bad file changes nothing", function() { var _p = json_stringify(proj.pal); return !palette_import("pal_bad.pal", 0) && json_stringify(proj.pal) == _p; }],
        ["do", function() { proj.pal[2] = 0x123456; proj.pal[5] = 0x112233; palette_import("pal_jasc.pal", 0); }],
        ["check", "imported; the colours after them and the picture stay", function() { return proj.pal[2] == 0xff0000 && proj.pal[5] == 0x112233 && json_stringify(proj.pixels) == var_test_keep; }],
        ["do", function() { undo_do(); }],
        ["check", "Undo", function() { return proj.pal[2] == rgb_machine(0x123456) || proj.pal[2] == 0x123456; }],
        ["do", function() { redo_do(); bd_panel = 2; }],
        ["click", "bd_pal_new"],
        ["do", function() { palette_import("pal_rgb.png", bd_pview); }],
        ["check", "into a named palette: 5 changed, the rest the main one's", function() { var _c = proj.palettes[bd_pview - 1].cols; return bd_pview > 0 && _c[4] == 0x0000aa && _c[5] == -1; }],
        ["do", function() { find_q = "lospec"; find_refresh(); }],
        ["check", "Find has it", function() { return find_test_has("Import a palette"); }]
    ];
}

/// Does palette file _f read as the five test colours, and nothing else?
function palimp_test_file(_f)
{
    var _r = palette_file_read(_f, 16);
    return _r.err == "" && _r.cut == 0 && array_equals(_r.cols, [0x000000, 0xffffff, 0xff0000, 0x00ff88, 0x0000aa]);
}

/// The steps of -adam_vartest 10: Home page 'Actors stay out of the HUD' (in.adam: a file from before it)
function hudkeep_test_steps()
{
    return [
        ["check", "an older game: off; a new one: on", function() { return !proj.hud_keep && !flag_on_disk(proj, 128) && project_new().hud_keep; }],
        ["click", "home_hudkeep"],
        ["check", "switched on, and on the disk", function() { return proj.hud_keep && flag_on_disk(proj, 128); }],
        ["check", "score row 0: lines 8 to 256", function() { var _h = hud_area(); return _h[0] == 8 && _h[1] == 256; }],
        ["do", function() { proj.hud_row = 31; }],
        ["check", "score row 31: lines 0 to 248", function() { var _h = hud_area(); return _h[0] == 0 && _h[1] == 248; }],
        ["do", function() { proj.hud_row = 0; undo_do(); }],
        ["check", "Undo", function() { return !proj.hud_keep; }],
        ["do", function() { redo_do(); proj = project_from_loaded(project_unpack(json_parse(project_to_json(proj)))); project_after_change(); }],
        ["check", "Redo, save and load keep it", function() { return proj.hud_keep; }],
        ["do", function() { find_q = "stay out"; find_refresh(); }],
        ["check", "Find has it", function() { return find_test_has("Actors stay out of the HUD"); }]
    ];
}

/// The steps of -adam_vartest 9: Backdrop page, Cycling tab (in.adam: a file from before it)
function cyc_test_steps()
{
    return [
        ["check", "an older game: none, disk version as before", function() { return array_length(proj.cycles) == 0 && cyc_test_disk()[0] < 33; }],
        ["do", function() { bd_sel = 4; }],
        ["click", "bd_cyc_new"],
        ["check", "New: colours 4 to 7", function() { return array_length(proj.cycles) == 1 && proj.cycles[0].from == 4 && proj.cycles[0].to == 7; }],
        ["pick", "bd_cyc_rate", "10 steps a second"],
        ["pick", "bd_cyc_dir", "Down the palette"],
        ["check", "speed and direction", function() { return proj.cycles[0].rate == 5 && proj.cycles[0].back; }],
        ["check", "on the disk: 4 colours from 4, 5 frames, down", function() { return array_equals(cyc_test_disk(), [33, 1, 4, 4, 5, 1]); }],
        ["check", "BOBs keep off them", function() { var _k = pal_nearest(proj, proj.pal[5], pal_count()); return _k < 4 || _k > 7; }],
        ["check", "the picture moves, not the palette", function() { var _s = cycles_source(cycles_used(proj, pal_count()), 4); return _s >= 4 && _s <= 7 && pal_shown(4) == proj.pal[4]; }],
        ["click", "bd_cyc_new"],
        ["check", "a second one takes free colours", function() { return array_length(proj.cycles) == 2 && array_length(cycles_used(proj, pal_count())) == 2; }],
        ["do", function() { proj.cycles[1].from = 6; proj.cycles[1].to = 9; }],
        ["check", "sharing colours: left out, and Build says so", function() { return array_length(cycles_used(proj, pal_count())) == 1 && var_test_warned("colour cycle"); }],
        ["click", "bd_cyc_del"],
        ["check", "Delete", function() { return array_length(proj.cycles) == 1 && proj.cycles[0].from == 4; }],
        ["do", function() { undo_do(); }],
        ["check", "Undo", function() { return array_length(proj.cycles) == 2; }],
        ["do", function() { redo_do(); var_test_keep = project_to_json(proj); proj = project_from_loaded(project_unpack(json_parse(var_test_keep))); project_after_change(); }],
        ["check", "save and load keep it", function() { return array_length(proj.cycles) == 1 && proj.cycles[0].rate == 5 && proj.cycles[0].back; }],
        ["do", function() { find_q = "waterfall"; find_refresh(); }],
        ["check", "Find has it", function() { return find_test_has("Colour cycling"); }]
    ];
}

/// The disk's version, then its colour cycles' count and the first one's four words (for the test)
function cyc_test_disk()
{
    var _r = adam_data_block(proj);
    var _out = [(buffer_peek(_r.buf, 4, buffer_u8) << 8) | buffer_peek(_r.buf, 5, buffer_u8)];
    if (_out[0] >= 33)
    {
        var _at = [116, 0];             // H_LOGIC, then LG_CYC
        var _o = 0;
        for (var i = 0; i < 2; i++)
        {
            _o = _at[i];
            var _v = 0;
            for (var b = 0; b < 4; b++) { _v = (_v << 8) | buffer_peek(_r.buf, _o + b, buffer_u8); }
            if (i == 0) { _at[1] = _v + 84; }
            _o = _v;
        }
        for (var w = 0; w < 5; w++) { array_push(_out, (buffer_peek(_r.buf, _o + w * 2, buffer_u8) << 8) | buffer_peek(_r.buf, _o + w * 2 + 1, buffer_u8)); }
    }
    buffer_delete(_r.buf);
    return _out;
}

/// The steps of -adam_vartest 8: Home page 'High scores' (in.adam: a file from before it)
function hi_test_steps()
{
    return [
        ["check", "off, also in a new game", function() { return !proj.hiscore_on && !flag_on_disk(proj, 64) && !project_new().hiscore_on; }],
        ["do", function() { shot_pages[0].ws = WS_HOME; }],
        ["click", "home_hiscore"],
        ["check", "switched on, and on the disk", function() { return proj.hiscore_on && flag_on_disk(proj, 64); }],
        ["do", function() { undo_do(); }],
        ["check", "Undo", function() { return !proj.hiscore_on; }],
        ["do", function() { redo_do(); proj = project_from_loaded(project_unpack(json_parse(project_to_json(proj)))); project_after_change(); }],
        ["check", "Redo, save and load keep it", function() { return proj.hiscore_on; }],
        ["do", function() { find_q = "leaderboard"; find_refresh(); }],
        ["check", "Find has it", function() { return find_test_has("High scores"); }]
    ];
}

/// The steps of -adam_vartest 7: Build page 'P pauses the game' (in.adam: a file from before it)
function pause_test_steps()
{
    return [
        ["check", "an older game: off", function() { return !proj.pause_on && !flag_on_disk(proj, 32); }],
        ["check", "a new game: on", function() { return project_new().pause_on; }],
        ["do", function() { shot_pages[0].ws = WS_BUILD; }],
        ["click", "build_pause"],
        ["check", "switched on, and on the disk", function() { return proj.pause_on && flag_on_disk(proj, 32); }],
        ["do", function() { var_test_keep = project_to_json(proj); proj = project_from_loaded(project_unpack(json_parse(var_test_keep))); project_after_change(); }],
        ["check", "save and load keep it", function() { return proj.pause_on; }],
        ["do", function() { var_test_keep = project_to_json(proj); proj = project_from_loaded(project_unpack(json_parse(var_test_keep))); project_after_change(); }],
        ["check", "saved again: the same file", function() { return project_to_json(proj) == var_test_keep; }],
        ["do", function() { proj.keys[9] = 0x19; }],
        ["check", "P is a fire key: not on the disk", function() { return !flag_on_disk(proj, 32); }],
        ["do", function() { proj.keys[9] = 0x60; find_q = "pause"; find_refresh(); }],
        ["check", "Find has it", function() { return find_test_has("P pauses the game"); }]
    ];
}

/// The steps of -adam_vartest 6: DO 51 'Shake the screen' (in.adam as for 1)
function shake_test_steps()
{
    return [
        ["pick", "rule_0_act", "Shake the screen"],
        ["check", "DO 51, X 3, Y 3, half a second", function() { var _d = proj.rules[0]; return _d.act == 51 && _d.target == 3 && _d.value == 3 && _d.to == 5; }],
        ["do", function() { undo_mark("shktest"); proj.rules[0].target = 7; proj.rules[0].value = 2; }],
        ["pick", "rule_0_sht", "1.5 s"],
        ["check", "its words", function() { return string_pos("shake the screen (X 7, Y 2 for 1.5 s)", logic_sentence(proj.rules[0])) > 0; }],
        ["check", "the disk line", function()
        {
            var _b = buffer_create(16, buffer_grow, 1);
            adf_do_line(_b, proj.rules[0], 16, 8);
            var _ok = (buffer_peek(_b, 1, buffer_u8) == 51 && buffer_peek(_b, 3, buffer_u8) == 15 && buffer_peek(_b, 4, buffer_u8) == 7 && buffer_peek(_b, 5, buffer_u8) == 2);
            buffer_delete(_b);
            return _ok;
        }],
        ["do", function() { undo_do(); }],
        ["check", "Undo", function() { return proj.rules[0].to == 5 && proj.rules[0].target == 7; }],
        ["do", function() { redo_do(); var_test_keep = project_to_json(proj); proj = project_from_loaded(project_unpack(json_parse(var_test_keep))); project_after_change(); }],
        ["check", "save and load keep it", function() { return project_to_json(proj) == var_test_keep && proj.rules[0].act == 51 && proj.rules[0].target == 7 && proj.rules[0].to == 15; }],
        ["do", function() { find_q = "earthquake"; find_refresh(); }],
        ["check", "Find has it", function() { return find_test_has("Shake the screen"); }]
    ];
}

/// The steps of -adam_vartest 5: the second button (in.adam as for 1; actor 1 is a platform player)
function btn2_test_steps()
{
    return [
        ["pick", "rule_0_when", "Second button is pressed"],
        ["check", "WHEN 26", function() { return proj.rules[0].when == 26 && string_pos("second button", logic_sentence(proj.rules[0])) > 0; }],
        ["do", function() { sel_actor = 0; shot_pages[0].ws = WS_ACTORS; }],
        ["pick", "act_jumpbtn", "Button 2"],
        ["check", "Jumps with button 2", function() { return proj.actors[0].jump_btn == 1; }],
        ["do", function() { undo_do(); }],
        ["check", "Undo", function() { return proj.actors[0].jump_btn == 0; }],
        ["do", function() { redo_do(); var_test_keep = project_to_json(proj); proj = project_from_loaded(project_unpack(json_parse(var_test_keep))); project_after_change(); }],
        ["check", "save and load keep it", function() { return project_to_json(proj) == var_test_keep && proj.actors[0].jump_btn == 1; }],
        ["do", function() { shot_pages[0].ws = WS_BUILD; }],
        ["check", "default keys X and Return", function() { return key_name(proj.keys[10]) == "X" && key_name(proj.keys[11]) == "Return"; }],
        ["do", function() { var _j = project_unpack(json_parse(var_test_keep)); _j.keys = [0x4c, 0x11, 0x4d, 0x21, 0x4f, 0x20, 0x4e, 0x22, 0x32, 0x60]; proj = project_from_loaded(_j); project_after_change(); }],
        ["check", "an older game that fires with X keeps X for fire only", function() { return array_length(proj.keys) == KEYS_COUNT && proj.keys[8] == 0x32 && proj.keys[10] == 255 && proj.keys[11] == 0x44; }],
        ["do", function() { find_q = "second button"; find_refresh(); find_jump(find_res[0]); }],
        ["check", "Find leads there", function() { return find_test_has("Jumps with the second button") && find_test_has("Second button is pressed"); }]
    ];
}

/// The steps of -adam_vartest 4: 16-colour sprites (Sprites page, the import, how many fit on
/// the hardware sprites). in.adam: Gem Hunter; needs spr16_rgb.png and spr16_ix.png beside the
/// project (two 16 x 24 cells of 15 colours; the second's numbers are 17-31)
function spr16_test_steps()
{
    return [
        ["do", function() { shot_pages[0].ws = WS_SPRITES; ws = WS_SPRITES; spr_sel = 0; undo_clear_all(); var_test_keep = json_stringify(proj.sprites[0]); }],
        ["pick", "spr_c16", "16 colours"],
        ["check", "15 colours, the first 3 kept", function() { var _o = json_parse(var_test_keep); return spr_is16(proj.sprites[0]) && proj.sprites[0].cols[2] == _o.cols[2] && proj.sprites[0].cols[3] == rgb_machine(proj.pal[4]); }],
        ["click", "spr_pen_14"],
        ["check", "pen 15", function() { return spr_pen == 15; }],
        ["click", "spr_grid"],
        ["check", "draws with it", function() { return array_contains(proj.sprites[0].px, 15) && spr_pens_used(0) >= (1 << 15); }],
        ["click", "spr_op_fliph"],
        ["click", "spr_op_copy"],
        ["do", function() { spr_sel = 5; }],
        ["click", "spr_op_paste"],
        ["check", "copy and paste keep 16 colours", function() { return array_equals(proj.sprites[5].px, proj.sprites[0].px) && spr_is16(proj.sprites[5]); }],
        ["do", function() { spr_sel = 6; }],
        ["check", "a 3-colour sprite next: a pen it has", function() { return spr_pen <= 3; }],
        ["do", function() { spr_sel = 0; }],
        ["pick", "spr_c16", "3 colours"],
        ["check", "back to 3: no pen past 3", function() { return array_length(proj.sprites[0].cols) == 3 && spr_pens_scan(proj.sprites[0]) < 16; }],
        ["do", function() { undo_do(); }],
        ["check", "Undo", function() { return spr_is16(proj.sprites[0]) && array_contains(proj.sprites[0].px, 15); }],
        ["do", function() { var_test_keep = project_to_json(proj); proj = project_from_loaded(project_unpack(json_parse(var_test_keep))); project_after_change(); }],
        ["check", "save and load keep everything", function() { return project_to_json(proj) == var_test_keep; }],
        ["do", function() { spr_sel = 20; spr_import_open("spr16_rgb.png"); spr_imp_cw = 16; spr_imp_ch = 24; spr_imp_key = 0; }],
        ["click", "spimp_16"],
        ["check", "import: 16-colour switch", function() { return spr_imp_16; }],
        ["click", "spimp_go"],
        ["check", "import: two sprites of 15 colours", function() { return !spr_imp_on && spr_is16(proj.sprites[20]) && spr_is16(proj.sprites[21]) && spr_pens_scan(proj.sprites[20]) == 0xfffe; }],
        ["do", function() { spr_sel = 22; spr_import_open("spr16_ix.png"); spr_imp_cw = 16; spr_imp_ch = 24; spr_imp_key = 0; }],
        ["click", "spimp_go"],
        ["check", "import by colour number: 17 is pen 1, 31 is pen 15", function() { return spr_is16(proj.sprites[22]) && proj.sprites[22].px[0] == 1 && proj.sprites[22].px[14] == 15 && proj.sprites[22].px[15] == 0; }],
        ["do", function() { spr_imp_16 = false; for (var i = 0; i < 6; i++) { proj.actors[i].sprite = 20; proj.actors[i].anim_sprite = -1; proj.actors[i].bob = false; for (var k = 0; k < array_length(proj.actors[i].anims); k++) { proj.actors[i].anims[k].frames = []; } } }],
        ["check", "four 16-colour hardware sprites, the rest BOBs", function() { var _a = actors_alloc_channels(); return _a.att[3] && _a.chan[3] == 6 && _a.chan[4] == -1 && _a.chan[6] == -1 && !_a.conflict[0]; }],
        ["check", "Build says so", function() { return var_test_warned("takes two of the 8 hardware sprites"); }],
        ["do", function() { proj.actors[1].bob = true; proj.actors[2].bob = true; proj.actors[3].bob = true; proj.actors[4].bob = true; proj.actors[5].bob = true; }],
        ["check", "drawn as BOBs they take none", function() { var _a = actors_alloc_channels(); return _a.att[0] && !_a.att[1] && _a.chan[1] == -1 && _a.chan[6] >= 2; }],
        ["check", "an ordinary sprite gets 3 of the 15", function() { var _a = actors_alloc_channels(); var _p = _a.chan[6] div 2; return _a.pair_cols[_p][0] == _a.pal16[_p * 4]; }],
        ["do", function() { for (var i = 0; i < 6; i++) { proj.actors[i].bob = false; } proj.tiles_on = true; }],
        ["check", "a tile world: three, then one ordinary", function() { var _d = actors_disk_places(proj); return _d.first[2] >= 0 && _d.first[3] < 0 && _d.first[6] >= 0 && _d.first[7] < 0 && _d.used == 7; }],
        ["check", "Build says who is left off", function() { return var_test_warned("is not on the disk: a tile world has 7"); }],
        ["do", function() { proj.tiles_on = false; proj.actors[1].bob = true; proj.actors[2].bob = true; proj.actors[4].bob = true; proj.actors[5].bob = true; sel_actor = 3; ds_map_replace(ui_scroll, "act_props", 100000); }]
    ];
}

/// Is a result called _name listed?
function find_test_has(_name)
{
    for (var i = 0; i < array_length(find_res); i++)
    {
        if (find_res[i].name == _name) { return true; }
    }
    return false;
}

/// The HUD's last field
function hud_test_last()
{
    return proj.ui.fields[array_length(proj.ui.fields) - 1];
}

/// Did building the disk warn with _part in it?
function var_test_warned(_part)
{
    var _r = adam_data_block(proj, true);
    buffer_delete(_r.buf);
    for (var i = 0; i < array_length(_r.warnings); i++)
    {
        if (string_pos(_part, _r.warnings[i]) > 0) { return true; }
    }
    return false;
}

/// One frame of the test, before the page is drawn (dev_shots_begin)
function var_test_frame()
{
    var _steps = [];
    if (var_test_hud) { _steps = hud_test_steps(); }
    else if (var_test_find) { _steps = find_test_steps(); }
    else if (var_test_spr) { _steps = spr16_test_steps(); }
    else if (var_test_btn) { _steps = btn2_test_steps(); }
    else if (var_test_shake) { _steps = shake_test_steps(); }
    else if (var_test_palimp) { _steps = palimp_test_steps(); }
    else if (var_test_keephud) { _steps = hudkeep_test_steps(); }
    else if (var_test_cyc) { _steps = cyc_test_steps(); }
    else if (var_test_hi) { _steps = hi_test_steps(); }
    else if (var_test_pause) { _steps = pause_test_steps(); }
    else { _steps = var_test_steps(); }
    if (var_test_i == 0 && var_test_t == 0)
    {
        // an error ends the run with its text in the results, not in a window nobody is watching
        exception_unhandled_handler(function(_e)
        {
            array_push(var_test_out, "FAIL step " + string(var_test_i) + ": " + _e.longMessage);
            lvt_write(var_test_file, var_test_out);
            return 1;
        });
    }
    if (var_test_i >= array_length(_steps))
    {
        lvt_write(var_test_file, var_test_out);
        var_test_on = false;
        ui_focus = "";
        return;
    }
    var _s = _steps[var_test_i];
    var _done = false;
    if (var_test_t == 0) { show_debug_message("ADAM vartest " + string(var_test_i) + " " + _s[0] + " " + string(_s[1])); }
    switch (_s[0])
    {
        case "click":
            if (var_test_t > 2)         // pressed: two frames for what it does (the control may be gone now)
            {
                _done = (var_test_t >= 4);
                break;
            }
            if (!ds_map_exists(var_test_rects, _s[1]))
            {
                var_test_late += 1;                     // (not drawn yet: give it a second)
                if (var_test_late < 60) { return; }
                array_push(var_test_out, "FAIL no control " + _s[1]);
                _done = true;
                break;
            }
            var _r = var_test_rects[? _s[1]];
            ui_mx = (_r[0] + _r[2]) * 0.5;
            ui_my = (_r[1] + _r[3]) * 0.5;
            if (var_test_t == 2)
            {
                ui_pressed = true;
                ui_pressed_raw = true;
                ui_held = true;
            }
            break;
        case "pick":
            // as a click in the open list leaves it for the drop-down
            if (var_test_t == 0 && !ds_map_exists(var_test_rects, _s[1]))
            {
                var_test_late += 1;
                if (var_test_late < 60) { return; }
                array_push(var_test_out, "FAIL no list " + _s[1]);
                _done = true;
                break;
            }
            if (var_test_t == 1)
            {
                ui_popup_open = false;
                ui_popup_result_id = _s[1];
                ui_popup_result = var_test_option(_s[1], _s[2]);
                if (ui_popup_result < 0) { array_push(var_test_out, "FAIL no '" + _s[2] + "' in " + _s[1]); }
            }
            if (var_test_t == 0)
            {
                var _q = var_test_rects[? _s[1]];
                ui_mx = (_q[0] + _q[2]) * 0.5;
                ui_my = (_q[1] + _q[3]) * 0.5;
                ui_pressed = true;
                ui_pressed_raw = true;
                ui_held = true;
            }
            _done = (var_test_t >= 3);
            break;
        case "type":
            if (var_test_t == 0)                // (the whole text, wherever the click put the caret)
            {
                ui_text_caret(_s[1], string_length(_s[1]));
            }
            if (var_test_t == 2) { ui_focus = ""; }
            _done = (var_test_t >= 3);
            break;
        case "do":
            _s[1]();
            _done = true;
            break;
        case "check":
            lvt_check(var_test_out, _s[1], _s[2]());
            _done = true;
            break;
    }
    var_test_t += 1;
    if (_done)
    {
        var_test_i += 1;
        var_test_t = 0;
        var_test_late = 0;
    }
}

/// The place of _text in the list that a click on _id has just opened
function var_test_option(_id, _text)
{
    if (ui_popup_id != _id) { return -1; }
    for (var i = 0; i < array_length(ui_popup_opts); i++)
    {
        if (ui_popup_opts[i] == _text) { return i; }
    }
    return -1;
}
