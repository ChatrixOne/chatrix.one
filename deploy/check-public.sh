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
[[ $fail == 0 ]] && echo "build looks good"
exit $fail
