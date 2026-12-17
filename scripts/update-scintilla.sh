#!/bin/sh
#
# Copyright:	2012, The Geany contributors
# License:		GNU GPL v2 or later

# Update Geany's bundled Scintilla from a given Scintilla source directory
# (e.g. an upstream Mercurial clone or tarball)


SCI_SRC=

# parse arguments
if [ $# -eq 2 ]; then
	SCI_SRC="$1"
	LEX_SRC="$2"
else
	echo "USAGE: $0 SCINTILLA_SOURCE_DIRECTORY LEXILLA_SOURCE_DIRECTORY" >&2
	exit 1
fi

# check source directory
if ! [ -f "$SCI_SRC/src/ScintillaBase.cxx" ]; then
	echo "'$SCI_SRC' is not a valid Scintilla source directory!" >&2
	exit 1
fi
if ! [ -f "$LEX_SRC/src/Lexilla.cxx" ]; then
	echo "'$LEX_SRC' is not a valid Lexilla source directory!" >&2
	exit 1
fi
# check destination directory
if ! [ -d .git ] || ! [ -f scintilla/version.txt ]; then
	echo "Please run this script from Geany's root source directory." >&2
	exit 1
fi

# make sure destination directory is clean
if git status -unormal -s scintilla | grep '^??'; then
	echo "Please clean scintilla directory from untracked files before." >&2
	exit 1
fi

sync_files()
{
	local dest="$1" src="$2"
	shift 2

	if ! [ -d "$dest" ]; then
		echo "$dest is not a directory." >&2;
		exit 1
	fi
	if ! [ -d "$src" ]; then
		echo "$src is not a directory." >&2;
		exit 1
	fi
	for pattern in "$@"; do
		# remove files not found in the source
		find "$dest" -maxdepth 1 -name "$pattern" | while read -r f; do
			test -e "$src/$(basename "$f")" || rm -f "$f"
		done
		# copy files, converting EOL
		find "$src" -maxdepth 1 -name "$pattern" | while read -r f; do
			dos2unix -k -q -n "$f" "$dest/$(basename "$f")" || (echo "dos2unix $f failed" >&2 ; exit 1)
		done || exit 1
	done
}

# purge executable bits
umask 111
# copy everything from scintilla but lexers
sync_files scintilla/src             "$SCI_SRC"/src     '*.cxx' '*.h'
sync_files scintilla/include         "$SCI_SRC"/include '*.h' '*.iface'
sync_files scintilla/gtk             "$SCI_SRC"/gtk     '*.c' '*.cxx' '*.h' '*.list'
sync_files scintilla                 "$SCI_SRC"         README License.txt version.txt
sync_files scintilla/lexilla/src     "$LEX_SRC"/src     '*.cxx'
sync_files scintilla/lexilla/include "$LEX_SRC"/include '*.h' '*.iface'
sync_files scintilla/lexilla/lexlib  "$LEX_SRC"/lexlib  '*.cxx' '*.h'
sync_files scintilla/lexilla/        "$LEX_SRC"         License.txt version.txt
# now copy the lexers we use
git -C scintilla/lexilla/lexers/ ls-files '*.cxx' | while read f; do
  sync_files "scintilla/lexilla/lexers" "$LEX_SRC/lexers/" "$f"
done

# apply our patch
git apply -p0 scintilla/scintilla_changes.patch || {
	echo "scintilla_changes.patch doesn't apply, please update it and retry."
	exit 1
}

echo "Upstream lexer catalogue changes:"
git diff -p --src-prefix= --dst-prefix= scintilla/lexilla/src/Lexilla.cxx

# show a nice success banner
echo "Scintilla update successful!" | sed 'h;s/./=/g;p;x;p;x'

#check whether there are removed files
if git status -unormal -s scintilla | grep '^ D'; then
	cat <<EOF

Deleted files above have been removed by the new Scintilla version and
should be removed from the build system (scintilla/Makefile.am and
meson.build), or restored if necessary.

EOF
fi

#check whether there are new files
if git status -unormal -s scintilla | grep '^??'; then
	cat <<EOF

Untracked files above have been introduced by the new Scintilla version and
should be added to version control if appropriate, or removed.

You can add them to Git with the command:
$ git add $(git status -unormal -s scintilla | grep '^??' | cut -b4- | sed '$!{s/$/ \\/};1!{s/^/          /}')

Don't forget to add new files to the build system (scintilla/Makefile.am
and meson.build).

EOF
fi

# check for possible changes to styles
if ! git diff --quiet scintilla/lexilla/include/SciLexer.h; then
	cat << EOF
Check the diff of scintilla/lexilla/include/SciLexer.h to see whether and which
mapping to add or update in src/highlightingmappings.h
(use git diff scintilla/lexilla/include/SciLexer.h).
Don't forget to also update the comment and string styles in
src/highlighting.c.

EOF
fi

# summary
cat << EOF
Don't forget to add or update the appropriate line in NEWS.
EOF
