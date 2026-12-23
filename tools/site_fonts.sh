#!/bin/sh
# 把 docs/index.html 用到的字從 App 的字型裡挑出來，做成網頁用的小字型。
# 需要：pip install fonttools brotli
cd "$(dirname "$0")/.." || exit 1
F=Omnidex/Resources/Fonts; O=docs/fonts; mkdir -p $O
sub() { python3 -m fontTools.subset "$F/$1" --text-file=docs/index.html --unicodes=U+20-7E --flavor=woff2 --layout-features='*' --output-file="$O/$2.woff2"; }
sub GenSenRounded2TW-H.otf round-h
sub GenSenRounded2TW-B.otf round-b
sub LXGWWenKaiTC-Medium.ttf kai
ls -l $O
