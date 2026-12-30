#!/bin/sh
# Writes build/appcast.xml, which tells Glimt about the version in Resources/Info.plist, and build/notes.md, both from
# CHANGELOG.md. The release fills in SIGNATURE and LENGTH, because only that part of it has the key.
set -eu
cd "$(dirname "$0")"
value() { sed -n "s|.*<key>$1</key><string>\(.*\)</string>.*|\1|p" Resources/Info.plist; }
version=$(value CFBundleShortVersionString)
mkdir -p build
awk -v heading="## $version" '$0 == heading { on = 1; next } /^## / { on = 0 } on' CHANGELOG.md | sed '/./,$!d' > build/notes.md
[ -s build/notes.md ] || { echo "CHANGELOG.md says nothing about $version"; exit 1; }
! grep -q ']]>' build/notes.md || { echo "The notes can't have ]]> in them"; exit 1; }
cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Glimt</title>
    <item>
      <title>Glimt $version</title>
      <link>https://github.com/erca-labs/glimt/releases/tag/v$version</link>
      <sparkle:version>$(value CFBundleVersion)</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(value LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
      <description sparkle:format="markdown"><![CDATA[
$(cat build/notes.md)
]]></description>
      <enclosure url="https://github.com/erca-labs/glimt/releases/download/v$version/Glimt.dmg" sparkle:edSignature="SIGNATURE" length="LENGTH" type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML
