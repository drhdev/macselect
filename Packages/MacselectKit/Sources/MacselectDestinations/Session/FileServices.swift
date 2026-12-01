import MacselectPorts

/// The file ports a destination needs. Destinations never touch `FileManager` themselves; the composition root
/// passes the file system adapter (or the in-memory fake in tests).
public struct DestinationFileServices: Sendable {
    public var reader: any FileSystemReading
    public var writer: any FileWriting
    public var copier: any FileCopying
    public var volumes: any VolumeInfoProviding

    public init(
        reader: any FileSystemReading, writer: any FileWriting, copier: any FileCopying,
        volumes: any VolumeInfoProviding
    ) {
        self.reader = reader
        self.writer = writer
        self.copier = copier
        self.volumes = volumes
    }
}
