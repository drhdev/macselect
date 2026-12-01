/// The example collection from concept §8 with concrete values instead of the "…" placeholders.
enum ConceptExampleFixture {
    static let json = """
        {
          "schemaVersion": 1,
          "id": "6F1C2B3A-0000-4000-8000-000000000001",
          "name": "Passwörter & Schlüssel",
          "layout": { "rootDrop": "flat" },
          "tree": [
            { "kind": "folder", "name": "Passwortmanager", "children": [
              { "kind": "rule", "label": "Enpass-Export",
                "source": { "folder": "~/Documents/Enpass Exports", "bookmark": "AAEC" },
                "patterns": ["*.json", "*.csv"], "select": { "newest": 1 },
                "recursive": false, "maxAgeDays": 30 }
            ]},
            { "kind": "folder", "name": "Schlüssel", "children": [
              { "kind": "item", "source": { "path": "~/.ssh", "bookmark": "AAEC" },
                "exclude": ["known_hosts.old"] },
              { "kind": "item", "source": { "path": "~/.gnupg/pubring.kbx", "bookmark": "AAEC" },
                "rename": null }
            ]},
            { "kind": "folder", "name": "Lizenzen", "children": [] }
          ],
          "action": {
            "type": "encryptedDMG",
            "mode": "newImageEachRun",
            "fileNameTemplate": "{collection}_{date:yyyy-MM-dd_HH-mm}.dmg",
            "password": "default",
            "askPasswordEachRun": false,
            "verify": "full"
          },
          "destinations": [
            { "type": "networkShare", "url": "smb://nas.local/backup/mac", "retention": { "keepLast": 5 } },
            { "type": "removableVolume", "volumeUUID": "A1B2C3D4-0000-4000-8000-000000000002", "subfolder": "macselect",
              "retention": { "keepLast": 1 }, "ejectAfterRun": true }
          ],
          "triggers": [
            { "type": "schedule", "weekday": 7, "time": "20:00", "catchUp": true },
            { "type": "volumeMount", "volumeUUID": "A1B2C3D4-0000-4000-8000-000000000002" }
          ]
        }
        """
}
