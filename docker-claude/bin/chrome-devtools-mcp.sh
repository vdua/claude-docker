#!/bin/sh
# Launches chrome-devtools-mcp under xvfb-run so Puppeteer has a virtual display.
exec xvfb-run --auto-servernum --server-args="-screen 0 1280x720x24" \
  npx chrome-devtools-mcp@latest
