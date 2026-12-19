# audiofix-merge.awk  -  ADDITIVE merge of a Samsung "_sec" audio policy into the default vendor policy.
#   awk -v bfile=SEC.xml -v module=primary -v sumfile=OUT.txt -f audiofix-merge.awk BASE.xml BASE.xml > MERGED.xml
#   (BASE is passed twice: pass 1 collects, pass 2 writes)
# - BASE stays the skeleton: its Bluetooth/A2DP/USB modules and includes are not touched.
# - Inside <module name="primary"> it adds the mixPorts / devicePorts / routes that exist only in SEC
#   (e.g. the VoIP tx/rx paths that give echo cancellation), and appends new sources to existing routes.
# - Anything Bluetooth-related (bluetooth, a2dp, sco, hearing aid, ble/le audio) is NEVER imported.
# - Elements present in both but with different flags are only reported.
# -v only=REGEX (lower-case) restricts which NEW ports are imported, e.g. only=voip
# POSIX awk (busybox / mawk / gawk).

function attr(s, a,    p, t) {
    p = index(s, " " a "=\"")
    if (p == 0) return ""
    t = substr(s, p + length(a) + 3)
    return substr(t, 1, index(t, "\"") - 1)
}
function norm(s) {
    gsub(/[ \t\r\n]+/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s); gsub(/ \/>/, "/>", s)
    return s
}
function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function selfclosed(s) { return (s ~ /\/>[ \t\r]*$/) }
function isbt(n,    l) {
    l = tolower(n)
    return (l ~ /bluetooth|a2dp|sco|hearing|le_audio|le audio|ble_|^bt[ _]|[ _]bt[ _]|[ _]bt$/)
}
# BASE is policy format 7.0: list attributes (samplingRates, channelMasks, flags) are SPACE separated.
# _sec is format 1.0: comma / pipe separated. Copying its text verbatim into a 7.0 file gives the
# parser garbage ("8000,16000,..." as one number) and audioserver aborted in AudioStreamOut::open.
function fixattr(s, a,    out, p, rest, q, v) {
    out = ""
    while ((p = index(s, " " a "=\"")) > 0) {
        out = out substr(s, 1, p + length(a) + 2)
        rest = substr(s, p + length(a) + 3); q = index(rest, "\"")
        v = substr(rest, 1, q - 1); gsub(/[,|]+/, " ", v); gsub(/ +/, " ", v)
        out = out v "\""; s = substr(rest, q + 1)
    }
    return out s
}
function v7fix(s) {
    if (!v7) return s
    s = fixattr(s, "samplingRates"); s = fixattr(s, "channelMasks"); s = fixattr(s, "flags")
    return s
}
function wanted(n) { return (only == "" || tolower(n) ~ only) }
function known(n) { return ((n in amix) || (n in adev) || (n in newname)) }
function bfinish(    n) {
    if (bkind == "mix")        { n = attr(bbuf, "name");    if (n != "") { bmix[n] = norm(bbuf); border[++nbm] = n; bflags[n] = attr(bbuf, "flags") } }
    else if (bkind == "dev")   { n = attr(bbuf, "tagName"); if (n != "") { bdev[n] = norm(bbuf); bdorder[++nbd] = n } }
    else if (bkind == "route") { broute[++nbr] = norm(bbuf) }
    bkind = ""; bbuf = ""
}
function prep(    i, n, r, s, k, j, p, keep, cnt, parts, a) {
    # new ports (present in SEC primary, absent in BASE primary, not Bluetooth)
    for (i = 1; i <= nbm; i++) { n = border[i]; if (!(n in amix) && !isbt(n) && wanted(n)) { newname[n] = 1; newmix[++nnm] = n } }
    for (i = 1; i <= nbd; i++) { n = bdorder[i]; if (!(n in adev) && !isbt(n) && wanted(n)) { newname[n] = 1; newdev[++nnd] = n } }
    for (i = 1; i <= nbr; i++) {
        r = broute[i]; s = attr(r, "sink")
        if (isbt(s)) continue
        if (!(s in asinglesink) && !known(s)) continue          # sink must exist in BASE or be imported
        k = split(attr(r, "sources"), parts, ","); keep = ""; cnt = 0; usesnew = (s in newname)
        for (j = 1; j <= k; j++) {
            p = trim(parts[j]); if (p == "" || isbt(p)) continue
            if (p in newname) usesnew = 1
            if (!known(p)) continue                              # never reference a port BASE does not have
            if (s in asinglesink) { if (p in newname) { keep = keep (keep == "" ? "" : ",") p; cnt++ } }   # augment existing route: only brand-new sources
            else { keep = keep (keep == "" ? "" : ",") p; cnt++ }
        }
        if (cnt == 0 || !usesnew) continue
        if (s in asinglesink) { aug[s] = aug[s] (aug[s] == "" ? "" : ",") keep }
        else {
            a = r; p = index(a, "sources=\"")
            if (p > 0) { a = substr(a, 1, p + 8) keep substr(a, p + 9 + index(substr(a, p + 9), "\"") - 1) }
            if (!(a in aroute)) newroute[++nnr] = a
        }
    }
}

BEGIN {
    if (module == "") module = "primary"
    bin = 0; bkind = ""
    while ((getline line < bfile) > 0) {
        if (bkind == "" && line ~ /<module[ \t]/) { bin = (attr(line, "name") == module); continue }
        if (!bin) continue
        if (bkind == "" && line ~ /<\/module>/) { bin = 0; continue }
        if (bkind == "") {
            if (line ~ /<mixPort[ \t]/)         bkind = "mix"
            else if (line ~ /<devicePort[ \t]/) bkind = "dev"
            else if (line ~ /<route[ \t]/)      bkind = "route"
            if (bkind != "") {
                bbuf = line
                if (selfclosed(line)) bfinish()
                else if (bkind == "route" && line ~ /<\/route>/) bfinish()
            }
        } else {
            bbuf = bbuf " " line
            if (bkind == "mix" && line ~ /<\/mixPort>/) bfinish()
            else if (bkind == "dev" && line ~ /<\/devicePort>/) bfinish()
            else if (bkind == "route" && (line ~ /\/>/ || line ~ /<\/route>/)) bfinish()
        }
    }
    close(bfile)
}

# ---------------- pass 1: what does BASE already have ----------------
NR == FNR {
    line = $0
    if (line ~ /<audioPolicyConfiguration[ \t]/ && attr(line, "version") ~ /^7/) v7 = 1
    if (line ~ /<module[ \t]/) { ain = (attr(line, "name") == module); if (ain) found = 1 }
    if (ain) {
        if (acol) { abuf = abuf " " line; if (line ~ /\/>/ || line ~ /<\/route>/) { aroute[norm(abuf)] = 1; acol = 0 } }
        else if (line ~ /<mixPort[ \t]/)    { n = attr(line, "name"); amix[n] = 1; aflags[n] = attr(line, "flags") }
        else if (line ~ /<devicePort[ \t]/) { adev[attr(line, "tagName")] = 1 }
        else if (line ~ /<route[ \t]/) {
            abuf = line
            if (selfclosed(line)) { aroute[norm(abuf)] = 1; if (attr(line, "sink") != "") asinglesink[attr(line, "sink")] = 1 }
            else if (line ~ /<\/route>/) aroute[norm(abuf)] = 1
            else acol = 1
        }
    }
    if (line ~ /<\/module>/) ain = 0
    next
}

# ---------------- pass 2: write ----------------
FNR == 1 { prep(); ain = 0 }
{
    line = $0
    if (line ~ /<module[ \t]/) ain = (attr(line, "name") == module)
    if (ain) {
        if (line ~ /<route[ \t]/ && selfclosed(line) && (attr(line, "sink") in aug) && aug[attr(line, "sink")] != "" && !(attr(line, "sink") in augdone)) {
            s = attr(line, "sink"); p = index(line, "sources=\"")
            if (p > 0) {
                rest = substr(line, p + 9); q = index(rest, "\"")
                line = substr(line, 1, p + 8) substr(rest, 1, q - 1) "," aug[s] substr(rest, q)
                augdone[s] = 1; ext_route++
            }
        }
        if ($0 ~ /<\/mixPorts>/)         { for (i = 1; i <= nnm; i++) { print "            " v7fix(bmix[newmix[i]]); add_mix++ } }
        else if ($0 ~ /<\/devicePorts>/) { for (i = 1; i <= nnd; i++) { print "            " v7fix(bdev[newdev[i]]); add_dev++ } }
        else if ($0 ~ /<\/routes>/)      { for (i = 1; i <= nnr; i++) { print "            " newroute[i]; add_route++ } }
    }
    if ($0 ~ /<\/module>/) ain = 0
    print line
}

END {
    printf "base_v7=%d\nmodule_found=%d\nadded_mix=%d\nadded_dev=%d\nadded_route=%d\nextended_route=%d\n", v7, found, add_mix, add_dev, add_route, ext_route > sumfile
    for (n in amix) if ((n in bflags) && aflags[n] != bflags[n]) printf "changed_flags=%s base[%s] sec[%s]\n", n, aflags[n], bflags[n] > sumfile
    close(sumfile)
}
