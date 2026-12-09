//
//  SSHConnections+Images.swift
//  Hangar
//

import AppKit

extension SSHConnections {
    /// How long one image has to reach the machine: 16 MiB over a slow link.
    static let stagingTimeout = Duration.seconds(120)

    func stage(_ images: [PastedImage], on machine: RemoteMachine) async throws(ImageStagingError) -> [String] {
        guard images.count <= PastedImage.countLimit else {
            throw .tooMany
        }

        let payloads = try await Self.bytes(of: images)

        if let failure = await whenOpen(to: machine) {
            throw .notReached(reason: failure.message)
        }

        let commands = commands(machine)
        var paths: [String] = []

        for (image, bytes) in zip(images, payloads) {
            do throws(ImageStagingError) {
                paths.append(try await stage(bytes, as: image.fileExtension, with: commands, on: machine))
            } catch {
                // What this paste kept already goes too: nothing of it is pasted. The
                // removal outlives a paste that was cancelled.
                if !paths.isEmpty {
                    ssh.spawn(commands.removeImages(paths))
                }

                throw error
            }
        }

        return paths
    }

    private func stage(_ bytes: Data, as fileExtension: String, with commands: SSHCommandLine, on machine: RemoteMachine) async throws(ImageStagingError) -> String {
        let token = String(format: "%08x", UInt32.random(in: .min ... .max))
        let run: ProcessRun

        do {
            run = try await ssh.run(commands.stageImage(extension: fileExtension, bytes: bytes.count, token: token), input: bytes, timeout: Self.stagingTimeout)
        } catch {
            // A connection whose network is gone may be what kept it from ending.
            if error == .timedOut {
                doubt(machine)
            }

            throw .failed(reason: error.message)
        }

        return try SSHCommandLine.stagedPath(from: run).get()
    }

    /// The bytes of each image, read away from the main actor: a file through its
    /// handle, at most one byte over the limit, whatever it is (a link, a device);
    /// a TIFF picture made PNG. None when one is over the limit, or they are together.
    @concurrent
    nonisolated private static func bytes(of images: [PastedImage]) async throws(ImageStagingError) -> [Data] {
        var payloads: [Data] = []
        var total = 0

        for image in images {
            let data = try bytes(of: image)

            total += data.count

            guard total <= PastedImage.totalByteLimit else {
                throw .tooMany
            }

            payloads.append(data)
        }

        return payloads
    }

    nonisolated private static func bytes(of image: PastedImage) throws(ImageStagingError) -> Data {
        let data: Data

        switch image {
        case .png(let png):
            data = png

        case .tiff(let tiff):
            guard let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
                throw .unreadable(reason: "the picture could not be made PNG")
            }

            data = png

        case .file(let path):
            do {
                let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))

                defer {
                    try? handle.close()
                }

                data = try handle.read(upToCount: PastedImage.byteLimit + 1) ?? Data()
            } catch {
                throw .unreadable(reason: error.localizedDescription)
            }
        }

        guard data.count <= PastedImage.byteLimit else {
            throw .tooLarge
        }

        return data
    }
}
