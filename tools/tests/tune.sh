#!/bin/bash
# One weight at a time on the half of the sentences that isn't judged: tune.sh name=value,value ... ; what helps is kept.
cd "$(dirname "$0")"; kept=""
score() { bash people.sh tune $1 | awk '/^en/{a=$0;split($0,x," ");for(i in x){if(x[i]=="wrong")e=x[i-1]; if(x[i]=="spoiled,")h=x[i-3]}} /^fr/{split($0,x," ");for(i in x){if(x[i]=="wrong")f=x[i-1]; if(x[i]=="spoiled,")h2=x[i-3]; if(x[i]=="became")k=x[i-1]}} END{print e+f+6*(h+h2)+2*k, "en",e,"fr",f,"spoiled",h,h2,"franko into english",k}'; }
best=$(score ""); echo "start: $best"
for a in "$@"; do n=${a%%=*}; for v in $(echo ${a#*=} | tr , ' '); do
  r=$(score "$kept $n=$v"); echo "$n=$v: $r"
  if awk -v a="${r%% *}" -v b="${best%% *}" 'BEGIN{exit !(a<b)}'; then best=$r; pick="$n=$v"; else :; fi
done; [ -n "${pick:-}" ] && kept="$kept $pick"; pick=""; done
echo "kept:$kept -> $best"
