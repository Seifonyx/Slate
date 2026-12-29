#!/bin/bash
# The simulated people, side by side: people.sh [tune|judge] [-v] [weight=value ...]. Prints: words, typed wrong, wrong in the end, right ones spoiled.
export LD_LIBRARY_PATH=$HOME/toolchains/compat PATH=$HOME/toolchains/swift-6.2-RELEASE-ubuntu24.04/usr/bin:$PATH
export SWIFT_BACKTRACE=enable=no; cd "$(dirname "$0")/../../Engine" || exit 1; T=$HOME/slate-people; mkdir -p $T
new=$(cat Sources/*.swift Tests/*.swift | md5sum | cut -c1-12)
[ -x $T/$new ] || { rm -f $T/*; swiftc -O -wmo -swift-version 5 -o $T/$new Sources/*.swift Tests/*.swift || exit 1; }
O=$(mktemp -d); trap 'rm -rf "$O"' EXIT
for i in 0 1 2 3 4 5 6; do $T/$new "$PWD" people en $i/7 "$@" > $O/en$i & done
for i in 0 1 2; do $T/$new "$PWD" people fr $i/3 "$@" > $O/fr$i & done; wait
for l in en fr; do
  cat $O/$l* | grep -v ^PEOPLE | cut -c1-1800 | head -4
  cat $O/$l* | awk -v l=$l '/^PEOPLE/{a+=$2;s+=$3;w+=$4;h+=$5;e+=$6;if($7>m)m=$7;k+=$8} END{printf "%s: %d words, %d missed keys in, %d still with the smarter keys, %d wrong in the end (%.1f%% of the slips gone), %d right ones spoiled, %d became another word, slowest key %.1f ms\n",l,a,s,k,w,100*(1-w/s),h,e,m/1000}'
done
