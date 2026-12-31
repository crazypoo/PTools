//
//  PTRichTextMediaController.swift
//  PToolsUIFoundation
//
// English: Resolve rich-media attachments for UIKit hosts with cancellation and generation checks.
// Español: Resuelve adjuntos multimedia para hosts UIKit con cancelación y comprobaciones de generación.
// 中文：为 UIKit 宿主解析富媒体附件，并提供取消与 generation 校验。
//

import Foundation
import UIKit

// English: Resolve image and video attachments with one controller, preserving generations during host reuse.
// Español: Resuelve adjuntos de imagen y vídeo con un solo controlador y conserva generaciones durante la reutilización.
// 中文：使用一个控制器解析图片和视频附件，并在宿主复用时保护 generation。
@MainActor
final class PTRichTextMediaController: NSObject {
    private weak var label: UILabel?
    private weak var textView: UITextView?
    private let richText: PTRichText
    private let loader: PTRichTextMediaLoader
    private var tokens: [UUID: PTRichTextMediaLoadToken] = [:]
    private var generations: [UUID: UInt64] = [:]
    private var resolvedImages: [UUID: (image: UIImage, size: CGSize)] = [:]
    private var pendingMediaIDs: Set<UUID> = []
    private var renderTask: Task<Void, Never>?
    private var ownerGeneration: UInt64 = 0

    init(richText: PTRichText,
         label: UILabel? = nil,
         textView: UITextView? = nil,
         loader: PTRichTextMediaLoader) {
        self.richText = richText
        self.label = label
        self.textView = textView
        self.loader = loader
        super.init()
    }

    func start() {
        // A controller can be reused by a host. Invalidate every prior load
        // before admitting the new attachment set.
        cancel()
        var attachments: [PTRichTextMediaAttachment] = []
        richText.value.enumerateAttribute(.attachment,
                                          in: NSRange(location: 0, length: richText.value.length),
                                          options: []) { value, _, _ in
            guard let attachment = value as? PTRichTextMediaTextAttachment,
                  !attachments.contains(where: { $0.id == attachment.media.id }) else {
                return
            }
            attachments.append(attachment.media)
        }
        attachments.forEach(load)
    }

    func cancel() {
        ownerGeneration &+= 1
        tokens.values.forEach { $0.cancel() }
        tokens.removeAll(keepingCapacity: false)
        generations.removeAll(keepingCapacity: false)
        renderTask?.cancel()
        renderTask = nil
        pendingMediaIDs.removeAll(keepingCapacity: false)
        resolvedImages.removeAll(keepingCapacity: false)
    }

    private func load(_ media: PTRichTextMediaAttachment) {
        let ownerGeneration = self.ownerGeneration
        let generation = (generations[media.id] ?? 0) &+ 1
        generations[media.id] = generation
        media.generation = generation
        media.loadState = .loading

        let task = Task { @MainActor [weak self, media] in
            guard let self else { return }
            do {
                let result: (image: UIImage, metadata: PTRichTextVideoMetadata)
                let displayImage: UIImage
                switch media.kind {
                case .image:
                    displayImage = try await loader.loadImage(source: media.source,
                                                              targetSize: media.displayConfiguration.preferredSize)
                    result = (displayImage, .init())
                case .video:
                    let configuration = media.videoConfiguration ?? PTRichTextVideoConfiguration()
                    let poster: UIImage
                    let metadata: PTRichTextVideoMetadata
                    if let posterSource = media.posterSource {
                        poster = try await loader.loadImage(source: posterSource,
                                                            targetSize: media.displayConfiguration.preferredSize)
                        metadata = configuration.showsDuration
                            ? await loader.loadVideoMetadata(source: media.source)
                            : .init()
                    } else {
                        let posterResult = try await loader.loadVideoPoster(source: media.source,
                                                                            frameNumber: configuration.thumbnailFrameNumber,
                                                                            time: configuration.thumbnailTime,
                                                                            targetSize: media.displayConfiguration.preferredSize)
                        poster = posterResult.image
                        metadata = posterResult.metadata
                    }
                    displayImage = PTRichTextVideoPosterRenderer.render(image: poster,
                                                                         metadata: metadata,
                                                                         configuration: configuration,
                                                                         id: media.id,
                                                                         sourceDigest: ptRichTextMediaSourceDigest(media.source))
                    result = (displayImage, metadata)
                }

                guard !Task.isCancelled,
                      self.ownerGeneration == ownerGeneration,
                      generations[media.id] == generation,
                      media.generation == generation else {
                    return
                }
                media.metadata = result.metadata
                media.loadState = .loaded
                tokens[media.id] = nil
                resolvedImages[media.id] = (
                    result.image,
                    media.displayConfiguration.resolvedSize(for: result.image,
                                                            naturalSize: result.metadata.naturalSize))
                pendingMediaIDs.insert(media.id)
                scheduleRender()
            } catch is CancellationError {
                guard self.ownerGeneration == ownerGeneration,
                      generations[media.id] == generation else { return }
                media.loadState = .cancelled
                tokens[media.id] = nil
            } catch {
                guard self.ownerGeneration == ownerGeneration,
                      generations[media.id] == generation else { return }
                media.loadState = .failed
                tokens[media.id] = nil
                let failureImage = media.failureImage
                    ?? PTRichTextMediaPlaceholder.image(size: media.displayConfiguration.placeholderSize(),
                                                        video: media.kind == .video)
                resolvedImages[media.id] = (
                    failureImage,
                    media.displayConfiguration.resolvedSize(for: failureImage))
                pendingMediaIDs.insert(media.id)
                scheduleRender()
            }
        }
        tokens[media.id] = PTRichTextMediaLoadToken(task: task)
    }

    private func scheduleRender() {
        guard renderTask == nil else { return }
        let ownerGeneration = self.ownerGeneration
        renderTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self,
                  !Task.isCancelled,
                  self.ownerGeneration == ownerGeneration else { return }
            self.renderTask = nil
            self.applyResolvedAttachments()
        }
    }

    private func applyResolvedAttachments() {
        guard !pendingMediaIDs.isEmpty else { return }
        pendingMediaIDs.removeAll(keepingCapacity: true)
        let updated = NSMutableAttributedString(attributedString: richText.value)
        updated.enumerateAttribute(.attachment,
                                   in: NSRange(location: 0, length: updated.length),
                                   options: []) { value, subrange, _ in
            guard let attachment = value as? PTRichTextMediaTextAttachment,
                  let resolved = resolvedImages[attachment.media.id] else {
                return
            }
            updated.addAttribute(.attachment,
                                 value: attachment.resolvedAttachment(with: resolved.image,
                                                                       size: resolved.size),
                                 range: subrange)
        }
        if let label {
            if let flowLabel = label as? PTRichTextFlowLabel {
                flowLabel.applyResolvedAttributedText(updated)
            } else {
                PTRichTextLabelRendering.apply(updated, to: label)
            }
        }
        if let textView {
            PTRichTextLabelRendering.apply(updated, to: textView)
        }
    }
}
