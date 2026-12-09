//
//  SSHConnections+Images.swift
//  Hangar
//

import Foundation

extension SSHConnections {
    /// How long an image has to reach the machine: 16 MiB over a slow link.
    static let stagingTimeout = Duration.seconds(120)

    func stage(_ image: PastedImage, on machine: RemoteMachine) async throws(ImageStagingError) -> String {
        let bytes = try Self.bytes(of: image)

        if let failure = await whenOpen(to: machine) {
            throw .notReached(reason: failure.message)
        }

        let run: ProcessRun

        do {
            run = try await ssh.run(commands(machine).stageImage(extension: image.fileExtension), input: bytes, timeout: Self.stagingTimeout)
        } catch {
            throw .failed(reason: error.message)
        }

        return try SSHCommandLine.stagedPath(from: run).get()
    }

    /// The image's bytes, read from its file when it has one; none of an image
    /// larger than the limit.
    private static func bytes(of image: PastedImage) throws(ImageStagingError) -> Data {
        switch image {
        case .data(let data):
            guard data.count <= PastedImage.byteLimit else {
                throw .tooLarge
            }

            return data

        case .file(let path):
            let size: Int

            do {
                size = try FileManager.default.attributesOfItem(atPath: path)[.size] as? Int ?? 0
            } catch {
                throw .unreadable(reason: error.localizedDescription)
            }

            guard size <= PastedImage.byteLimit else {
                throw .tooLarge
            }

            do {
                let data = try Data(contentsOf: URL(fileURLWithPath: path))

                // A file that grew since it was measured is measured again.
                guard data.count <= PastedImage.byteLimit else {
                    throw ImageStagingError.tooLarge
                }

                return data
            } catch let error as ImageStagingError {
                throw error
            } catch {
                throw .unreadable(reason: error.localizedDescription)
            }
        }
    }
}
