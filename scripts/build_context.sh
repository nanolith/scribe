#!/bin/sh

echo "---"
echo "Source Code"
echo "---"

gather_context src haskell "*.hs"
gather_context . cabal "scribe.cabal"

echo "---"
echo "Web Assets"
echo "---"

gather_context assets html "*.html"

echo "---"
echo "Design Document"
echo "---"

gather_context docs markdown "design.md"

echo "---"
echo "UI Design Document"
echo "---"

gather_context docs markdown "design_ui.md"

echo "---"
echo "Implementation Plan"
echo "---"

gather_context docs markdown "implementation_plan.md"
