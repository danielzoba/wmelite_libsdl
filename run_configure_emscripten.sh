#!/bin/bash

# mkdir -p build
# cd build
emconfigure ./configure --host=asmjs-unknown-emscripten --disable-assembly --disable-threads --disable-cpuinfo CFLAGS="-O2"
