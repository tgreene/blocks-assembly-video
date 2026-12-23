#!/bin/sh
# build.sh            -> ./blocks    (self-extracting, < 16384 bytes)
# build.sh debug A B  -> build/debug, plays visuals from second A to B and prints fps
set -e
cd "$(dirname "$0")"; mkdir -p build
python3 tools/minify.py src/shader.metal build/shader.min.metal
O=build/raw; F=
[ "$1" = debug ] && { O=build/debug; F="-DDEBUG -DSTART=$2 -DSTOP=$3"; }
clang -arch arm64 -mmacosx-version-min=14.0 $F src/main.S src/synth.S -o $O \
  -framework Cocoa -framework Metal -framework QuartzCore -framework AudioToolbox -framework CoreGraphics \
  -Wl,-dead_strip,-x,-no_function_starts,-no_source_version,-no_data_in_code_info
[ "$1" = debug ] && exit
strip -x $O 2>/dev/null; codesign -f -s - -i s $O 2>/dev/null
# stub: unpack to a private temp file, run it, clean up
{ printf '#!/bin/sh\nt=`mktemp`;tail -n+3 "$0"|gunzip>$t;chmod +x $t;$t;rm $t;exit\n'; gzip -9nc $O; } > blocks
chmod +x blocks
n=$(stat -f %z blocks); echo "blocks: $n bytes ($((16384-n)) to spare; unpacked $(stat -f %z $O))"
[ $n -lt 16384 ]
