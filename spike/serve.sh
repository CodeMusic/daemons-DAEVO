#!/bin/bash
# THROWAWAY. Serves out/ to the home network on port 4790 until stopped with Ctrl-C.
cd "$(dirname "$0")/out" && exec python3 -m http.server 4790
