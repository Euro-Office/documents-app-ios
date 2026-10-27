#!/bin/sh
# SPDX-FileCopyrightText: 2026 Euro-Office contributors
# SPDX-License-Identifier: AGPL-3.0-only

# Converts Nextcloud's example templates (ODF) to OOXML and renders a thumbnail of each
# converted file's first printed page (spreadsheets as printed, not their whole sheet), with
# editors-engine's eo-render:
#   templates.sh <runtime dir with eo-render> <templates dir> <output dir> [compare dir]
# The templates dir is document-corpus' samples/. Left out: business-model-canvas (its print layout
# loses the headers) and triangle (it needs the font Agdasima, which isn't bundled).
# With a compare dir, the originals' first pages go there too, to check the conversion.
set -eu
runtime=$1 templates=$2 out=$3 compare=${4:-}
mkdir -p "$out" ${compare:+"$compare"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# document, PDF to save it as; then the PDF's first page as a JPEG
thumbnail() {
    (cd "$runtime" && DYLD_LIBRARY_PATH=. ./eo-render . "$1" "$work/save" 0.05 "$work/print.pdf" >/dev/null 2>&1)
    (cd "$runtime" && DYLD_LIBRARY_PATH=. ./eo-render . "$work/print.pdf" "$work/render" 0.75 >/dev/null 2>&1)
    sips -s format jpeg -s formatOptions 80 "$work/render/page1.png" --out "$2" >/dev/null
    rm -rf "$work/save" "$work/render" "$work/print.pdf"
}

for source in "$templates"/nextcloud-template-*.od[tsp]; do
    name=$(basename "$source"); name=${name#nextcloud-template-}
    case $name in
        business-model-canvas.ods | triangle.odp) continue ;;
    esac
    case $name in
        *.odt) target=${name%.odt}.docx ;;
        *.ods) target=${name%.ods}.xlsx ;;
        *.odp) target=${name%.odp}.pptx ;;
    esac
    (cd "$runtime" && DYLD_LIBRARY_PATH=. ./eo-render . "$source" "$work/convert" 0.05 "$out/$target" >/dev/null 2>&1)
    rm -rf "$work/convert"
    thumbnail "$out/$target" "$out/$target.jpg"
    [ -z "$compare" ] || thumbnail "$source" "$compare/$target.jpg"
    echo "$target"
done
