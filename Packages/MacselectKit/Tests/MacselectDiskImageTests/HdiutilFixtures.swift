/// Recorded-style `hdiutil -plist` output used by the stage-1 tests.
enum HdiutilFixtures {
    static let createOutput = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <array>
            <string>/tmp/macselect-test/run.sparseimage</string>
        </array>
        </plist>
        """

    static let convertOutput = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <array>
            <string>/tmp/macselect-test/Keys_2026-12-01.dmg</string>
        </array>
        </plist>
        """

    /// An APFS image: whole disk, APFS partition, synthesized container and the mounted volume.
    static let attachOutput = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>system-entities</key>
            <array>
                <dict>
                    <key>content-hint</key>
                    <string>GUID_partition_scheme</string>
                    <key>dev-entry</key>
                    <string>/dev/disk7</string>
                    <key>potentially-mountable</key>
                    <false/>
                    <key>unmapped-content-hint</key>
                    <string>GUID_partition_scheme</string>
                </dict>
                <dict>
                    <key>content-hint</key>
                    <string>Apple_APFS</string>
                    <key>dev-entry</key>
                    <string>/dev/disk7s1</string>
                    <key>potentially-mountable</key>
                    <false/>
                </dict>
                <dict>
                    <key>content-hint</key>
                    <string>EF57347C-0000-11AA-AA11-00306543ECAC</string>
                    <key>dev-entry</key>
                    <string>/dev/disk8</string>
                    <key>potentially-mountable</key>
                    <false/>
                </dict>
                <dict>
                    <key>content-hint</key>
                    <string>41504653-0000-11AA-AA11-00306543ECAC</string>
                    <key>dev-entry</key>
                    <string>/dev/disk8s1</string>
                    <key>mount-point</key>
                    <string>/tmp/macselect-test/mounts/dmg.Ab12Cd</string>
                    <key>potentially-mountable</key>
                    <true/>
                    <key>volume-kind</key>
                    <string>apfs</string>
                </dict>
            </array>
        </dict>
        </plist>
        """

    /// Two attached images, one of them without a mounted volume.
    static let infoOutput = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>framework</key>
            <string>700.1</string>
            <key>images</key>
            <array>
                <dict>
                    <key>image-path</key>
                    <string>/tmp/macselect-test/run.sparseimage</string>
                    <key>image-encrypted</key>
                    <true/>
                    <key>system-entities</key>
                    <array>
                        <dict>
                            <key>dev-entry</key>
                            <string>/dev/disk7</string>
                        </dict>
                        <dict>
                            <key>dev-entry</key>
                            <string>/dev/disk8s1</string>
                            <key>mount-point</key>
                            <string>/tmp/macselect-test/mounts/dmg.Ab12Cd</string>
                        </dict>
                    </array>
                </dict>
                <dict>
                    <key>image-path</key>
                    <string>/Users/someone/Downloads/Installer.dmg</string>
                    <key>system-entities</key>
                    <array>
                        <dict>
                            <key>dev-entry</key>
                            <string>/dev/disk9</string>
                        </dict>
                    </array>
                </dict>
            </array>
        </dict>
        </plist>
        """
}
