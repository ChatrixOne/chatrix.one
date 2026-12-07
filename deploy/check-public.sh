#!/bin/bash
# Refuses a build that would break the live site: missing pages, or leftovers
# of a "hugo server" build (livereload script, localhost URLs in sitemaps).
set -euo pipefail
dir=${1:-public}
fail=0
for f in index.html bg/index.html en/index.html sitemap.xml robots.txt styles.css app.js theme-init.js; do
    [[ -s "${dir}/${f}" ]] || { echo "missing: ${f}"; fail=1; }
done
if grep -rlE 'livereload|localhost:1313' "$dir"; then
    echo "dev-server leftovers in the files above (build with hugo, not hugo server)"
    fail=1
fi
if grep -ohE '<loc>[^<]*' "$dir"/sitemap.xml "$dir"/*/sitemap.xml | grep -v '<loc>https://chatrix.one/'; then
    echo "sitemap URLs outside https://chatrix.one/"
    fail=1
fi
# Structured data (layouts/partials/structured-data.html): search engines
# ignore broken JSON-LD without a word, so both homepages must have a block
# that parses and names the WebSite.
python3 -I - "$dir" << 'PY' || fail=1
import json, re, sys
bad = 0
for page in ("index.html", "bg/index.html"):
    html = open(f"{sys.argv[1]}/{page}", encoding="utf-8").read()
    blocks = re.findall(r'<script type="?application/ld\+json"?>(.*?)</script>', html, re.S)
    try:
        graph = [n for b in blocks for n in json.loads(b).get("@graph", [])]
    except ValueError as e:
        print(f"{page}: JSON-LD does not parse: {e}"); bad = 1; continue
    if not any(n.get("@type") == "WebSite" and n.get("name") for n in graph):
        print(f"{page}: no JSON-LD WebSite with a name"); bad = 1
sys.exit(bad)
PY
# robots.txt names the sitemap (layouts/robots.txt).
grep -qx 'Sitemap: https://chatrix.one/sitemap.xml' "$dir"/robots.txt 2>/dev/null \
    || { echo "robots.txt: no line 'Sitemap: https://chatrix.one/sitemap.xml'"; fail=1; }
# A page with a robots noindex meta must not be in a sitemap: Search
# Console reports each one as an error ("Submitted URL marked noindex").
# Exclude it with "sitemap: {disable: true}" in its front matter.
for url in $(grep -ohE '<loc>https://chatrix\.one/[^<]*' "$dir"/sitemap.xml "$dir"/*/sitemap.xml | sed 's|^<loc>https://chatrix\.one/||'); do
    page="${dir}/${url}"; [[ -z $url || $url == */ ]] && page="${page}index.html"
    [[ -s $page ]] || { echo "sitemap URL without a page: /${url}"; fail=1; continue; }
    if grep -qiE '<meta[^>]*name="?robots"?[^>]*noindex' "$page"; then
        echo "sitemap lists a noindex page: /${url}"
        fail=1
    fi
done
# The join QR codes must use the site's own colours (--accent / --bg in
# styles.css), so a redrawn QR can't bring back an off-brand green unnoticed.
# The logo in the middle is an embedded PNG and is not checked here.
site_colours=$(grep -oiE -- '--(accent|bg):[[:space:]]*#[0-9a-f]{6}' "$dir"/styles.css | grep -oiE '#[0-9a-f]{6}' | tr 'A-F' 'a-f' | sort -u)
for f in "$dir"/images/chatrix-one-join-*.svg; do
    [[ -s $f ]] || { echo "missing: join QR images"; fail=1; continue; }
    for c in $(grep -oiE 'fill="#[0-9a-f]{6}"' "$f" | grep -oiE '#[0-9a-f]{6}' | tr 'A-F' 'a-f' | sort -u); do
        grep -qx -- "$c" <<<"$site_colours" || { echo "${f#"$dir"/}: colour $c is not an --accent or --bg in styles.css"; fail=1; }
    done
done
[[ $fail == 0 ]] && echo "build looks good"
exit $fail
