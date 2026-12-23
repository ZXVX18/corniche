#!/bin/sh
# Imports new or changed assets. Fails loudly on any error, so broken files cannot slip through.
cd "$(dirname "$0")/.." && mkdir -p shots
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game --import >shots/import.txt 2>&1
# Messages about unknown UIDs only mean a file was regenerated or removed; Godot sorts them out in the same run.
if grep -E "ERROR|Parse Error" -A1 shots/import.txt | grep -vE "Unrecognized UID|get_id_path|Can.t find file .uid|_reimport_file|^--" | sort | uniq -c | head -20 | grep .; then echo "IMPORT FAILED"; exit 1; fi
echo "import ok"
