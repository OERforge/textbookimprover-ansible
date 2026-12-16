#!/bin/sh
# TextbookImprover's manual pages, built by the textbookimprover role:
#
#   man-pages.sh build CLONE COMMIT DEST NOTE
#   man-pages.sh remove DEST NOTE
#
# build has the clone's util/man-pages.py build the pages with the Pandoc
# first on PATH, their links to the documentation pointing into the clone,
# and puts them in DEST/man1 and DEST/man7, unless NOTE says the pages
# there are already COMMIT's. Then it removes the pages an earlier build
# put there that this one didn't, and writes NOTE: COMMIT on its first
# line, and a line for each page, as man1/textbookimprover-convert.1.
# remove takes away the pages NOTE names, and NOTE. Nothing in DEST that
# NOTE doesn't name is touched, and NOTE's names are taken only if they're
# the names of TextbookImprover's pages.
#
# After a build or a removal, man-db's index of the person's own pages is
# made again, for apropos and whatis. The last line it prints says what it
# did: "current", "built <n>", "removed <n>", or "no pandoc", when there's no
# Pandoc to build with.
set -eu

# man-db's index of the person's own pages, from the folders their PATH
# gives man; nothing if man-db isn't there, or can't.
index() {
    if command -v mandb >/dev/null 2>&1; then
        mandb --user-db --quiet >/dev/null 2>&1 || true
    fi
}

# A page's name as NOTE gives it: one of TextbookImprover's, in man1 or
# man7, with nothing that could lead out of DEST.
page_name() {
    case $1 in
        *[!A-Za-z0-9._/-]* | */*/* | *..*) return 1 ;;
        man1/textbookimprover*.1 | man7/textbookimprover*.7) return 0 ;;
        *) return 1 ;;
    esac
}

# Removes DEST/$1 if it's a file or a link, never a folder.
remove_page() {
    if [ -L "$dest/$1" ] || [ -f "$dest/$1" ]; then
        rm -f "$dest/$1"
        removed=$((removed + 1))
    fi
}

mode=${1:-}
case $mode in
    build) [ $# -eq 5 ] || { echo "usage: $0 build CLONE COMMIT DEST NOTE" >&2; exit 2; }
           clone=$2 commit=$3 dest=$4 note=$5 ;;
    remove) [ $# -eq 3 ] || { echo "usage: $0 remove DEST NOTE" >&2; exit 2; }
            dest=$2 note=$3 ;;
    *) echo "usage: $0 build CLONE COMMIT DEST NOTE, or $0 remove DEST NOTE" >&2; exit 2 ;;
esac

old_commit=
old_pages=
if [ -f "$note" ]; then
    old_commit=$(sed -n 1p "$note")
    old_pages=$(sed 1d "$note")
fi
removed=0

if [ "$mode" = remove ]; then
    for page in $old_pages; do
        page_name "$page" && remove_page "$page"
    done
    rm -f "$note"
    [ "$removed" -eq 0 ] || index
    echo "removed $removed"
    exit 0
fi

# The pages are COMMIT's, and each is where it was put.
if [ "$old_commit" = "$commit" ] && [ -n "$old_pages" ]; then
    current=yes
    for page in $old_pages; do
        if ! page_name "$page" || [ ! -f "$dest/$page" ]; then
            current=
            break
        fi
    done
    if [ -n "$current" ]; then
        echo current
        exit 0
    fi
fi

if ! command -v pandoc >/dev/null 2>&1; then
    echo "no pandoc"
    exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Python's cache isn't left in the clone.
if ! PYTHONDONTWRITEBYTECODE=1 python3 "$clone/util/man-pages.py" --build "$work/man" \
        --docs-url "file://$clone/" > "$work/out" 2>&1; then
    cat "$work/out" >&2
    exit 1
fi
new_pages=$(cd "$work/man" && find man1 man7 -type f 2>/dev/null | LC_ALL=C sort)
if [ -z "$new_pages" ]; then
    cat "$work/out" >&2
    echo "util/man-pages.py built no pages" >&2
    exit 1
fi
for page in $new_pages; do
    if ! page_name "$page"; then
        echo "util/man-pages.py built $page, which isn't a page of TextbookImprover's name" >&2
        exit 1
    fi
done

# Each written beside its place and moved into it, so that a link standing
# there is replaced, not written through.
for page in $new_pages; do
    folder=$dest/${page%/*}
    mkdir -p "$folder"
    if [ -d "$dest/$page" ] && [ ! -L "$dest/$page" ]; then
        echo "$dest/$page is a folder, where the page goes" >&2
        exit 1
    fi
    part=$(mktemp "$folder/.textbookimprover-ansible.XXXXXX")
    cat "$work/man/$page" > "$part"
    chmod 0644 "$part"
    mv -f "$part" "$dest/$page"
done

listed=" $(printf '%s\n' "$new_pages" | tr '\n' ' ')"
for page in $old_pages; do
    page_name "$page" || continue
    case $listed in
        *" $page "*) ;;
        *) remove_page "$page" ;;
    esac
done

mkdir -p "${note%/*}"
part=$(mktemp "${note%/*}/.man-pages.XXXXXX")
{ echo "$commit"; echo "$new_pages"; } > "$part"
chmod 0644 "$part"
mv -f "$part" "$note"
index
echo "built $(echo "$new_pages" | wc -l | tr -d ' ')"
