#!/bin/zsh
# Subset the app's bundled fonts to Latin and write WOFF2 files for the landing page (site/fonts/).
# The page self-hosts its fonts so it makes no requests to Google. Installs fonttools into
# build/fonts-venv the first time.
set -euo pipefail

root=${0:A:h:h}
venv=$root/build/fonts-venv
out=$root/site/fonts

if [[ ! -x $venv/bin/pyftsubset ]]; then
  python3 -m venv $venv
  $venv/bin/pip install -q fonttools brotli
fi

mkdir -p $out
# Basic Latin, Latin-1, curly quotes, dashes, bullet, ellipsis, degree, arrows.
unicodes="U+0020-007E,U+00A0-00FF,U+2013-2014,U+2018-201D,U+2022,U+2026,U+2190-2199,U+2197"

subset() {
  $venv/bin/pyftsubset "$root/CompyCoach/$1" --unicodes="$unicodes" --flavor=woff2 \
    --layout-features='kern,liga,tnum,lnum' --output-file="$out/$2"
  print "site/fonts/$2  $(( $(stat -f%z "$out/$2") / 1024 )) KB"
}

subset "BigShoulders-VariableFont_opsz,wght.ttf" big-shoulders.woff2
subset "Cabin-VariableFont_wdth,wght.ttf" cabin.woff2
subset "Harmattan-Regular.ttf" harmattan-400.woff2
subset "Harmattan-Medium.ttf" harmattan-500.woff2
