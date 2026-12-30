#!/bin/sh

HEADER=/usr/share/ucode/luci/template/themes/bootstrap/header.ut
BEGIN_MARKER='<!-- BEGIN STORA NAS PASSWORD WARNING -->'
END_MARKER='<!-- END STORA NAS PASSWORD WARNING -->'
TMP="${HEADER}.tmp.$$"

fail() {
    echo "Error: $*" >&2
    rm -f "$TMP"
    exit 1
}

[ -f "$HEADER" ] || fail "LuCI Bootstrap header not found: $HEADER"

case "$1" in
enable)
    if grep -qF "$BEGIN_MARKER" "$HEADER"; then
        exit 0
    fi

    if ! awk '
        !inserted && /<div id="maincontent" class="container">/ {
            print
            print "\t\t\t<!-- BEGIN STORA NAS PASSWORD WARNING -->"
            print "\t\t\t<div class=\"alert-message warning\">"
            print "\t\t\t\t<h4>Default NAS password!</h4>"
            print "\t\t\t\t<p>The SMB and WebDAV \"nas\" account is still using the default password. Change it under System &gt; Custom Commands &gt; Change NAS Password.</p>"
            print "\t\t\t</div>"
            print "\t\t\t<!-- END STORA NAS PASSWORD WARNING -->"
            inserted = 1
            next
        }
        { print }
        END { if (!inserted) exit 1 }
    ' "$HEADER" > "$TMP"; then
        fail "LuCI Bootstrap header layout did not match"
    fi

    mv "$TMP" "$HEADER" || fail "could not update LuCI Bootstrap header"
    ;;
disable)
    if ! grep -qF "$BEGIN_MARKER" "$HEADER"; then
        exit 0
    fi

    if ! awk -v begin="$BEGIN_MARKER" -v end="$END_MARKER" '
        index($0, begin) {
            if (inside || seen_begin) {
                failed = 1
                exit
            }
            inside = 1
            seen_begin = 1
            next
        }
        index($0, end) {
            if (!inside) {
                failed = 1
                exit
            }
            inside = 0
            seen_end = 1
            next
        }
        !inside { print }
        END {
            if (failed || inside || !seen_begin || !seen_end)
                exit 1
        }
    ' "$HEADER" > "$TMP"; then
        fail "NAS warning markers in LuCI Bootstrap header are incomplete"
    fi

    mv "$TMP" "$HEADER" || fail "could not update LuCI Bootstrap header"
    ;;
*)
    echo "Usage: $0 {enable|disable}" >&2
    exit 2
    ;;
esac

rm -f /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
