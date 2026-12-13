//
//  PTChatVoiceCell.swift
//  LiXinCEO
//
//  Created by 邓杰豪 on 2024/4/2.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif
import AVFoundation
import SnapKit

@MainActor
public class PTChatVoiceCell: PTChatBaseCell {
    
    public static let ID = "PTChatVoiceCell"

    var audioCachePath:URL?
    private var audioFileLease: PTAudioFileLease?
    var audioDuration:Float = 0
    private var audioGeneration = 0
    internal var requestPlayback: (() -> Void)?
    private var playAfterLoad = false
    private var durationLoading = false
    private struct AudioInfo { let duration: Float; let lease: PTAudioFileLease }
    private static let broker = PTChatResourceBroker<AudioInfo>(maximumActive: 3, budget: PTChatResourceBudget.shared)
    private var audioToken: UUID?

    public var cellModel:PTChatListModel! {
        didSet {
            guard let cellModel else { return }
            setBaseSubviews(cellModel: cellModel)
            dataContentSets(cellModel: cellModel)
            configureContent(cellModel: cellModel)
        }
    }
    
    fileprivate var audioPlayer: AVAudioPlayer?
    private var progressTask: Task<Void, Never>?
    fileprivate var isPaused: Bool = false

    lazy var playButton:UIButton = {
        let view = UIButton(type: .custom)
        view.setImage(self.chatConfiguration.playButtonImage, for: .normal)
        view.setImage(self.chatConfiguration.pauseButtonImage, for: .selected)
        view.isSelected = false
        // 播放按钮点击事件
        view.addActionHandlers { [weak self] sender in
            guard let self, self.cellModel != nil else { return }
            sender.isSelected.toggle()
            if sender.isSelected {
                self.requestPlayback?()
                if let cachePath = self.audioCachePath {
                    let localURL = cachePath.isFileURL ? cachePath : URL(fileURLWithPath: cachePath.path)
                    self.startAudioPlayback(from: localURL)
                } else {
                    self.playAfterLoad = true
                    if !self.durationLoading { self.configureContent(cellModel: self.cellModel) }
                }
            } else {
                self.playAfterLoad = false
                self.pauseAudioPlayback()
            }
        }
        return view
    }()
    
    lazy var durationLabel: UILabel = {
        let durationLabel = UILabel()
        durationLabel.textAlignment = .right
        durationLabel.font = self.chatConfiguration.durationFont
        durationLabel.textColor = self.chatConfiguration.durationColor
        durationLabel.text = "0:00"
        return durationLabel
    }()
    
    public lazy var progressView: UIProgressView = {
        let progressView = UIProgressView(progressViewStyle: .default)
        progressView.progress = 0.0
        progressView.tintColor = self.chatConfiguration.progressColor
        return progressView
    }()
    
    public override init(frame: CGRect) {
        super.init(frame: frame)
        setupSubviews()
    }
    
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSubviews()
    }
    
    deinit {
        let token = audioToken
        Task { @MainActor in PTChatVoiceCell.broker.cancel(token) }
        progressTask?.cancel()
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        audioGeneration += 1
        Self.broker.cancel(audioToken)
        audioToken = nil
        requestPlayback = nil
        durationLoading = false
        playAfterLoad = false
        progressTask?.cancel()
        progressTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        audioCachePath = nil
        audioFileLease = nil
        audioDuration = 0
        isPaused = false
        playButton.isSelected = false
        progressView.progress = 0
        durationLabel.text = "0:00"
        durationLabel.accessibilityLabel = nil
        cellModel = nil
    }
    
    func dataContentSets(cellModel:PTChatListModel) {
        playAfterLoad = false
        playButton.isSelected = false
        playButton.setImage(chatConfiguration.playButtonImage, for: .normal)
        playButton.setImage(chatConfiguration.pauseButtonImage, for: .selected)
        durationLabel.font = chatConfiguration.durationFont
        durationLabel.textColor = chatConfiguration.durationColor
        progressView.tintColor = chatConfiguration.progressColor
        if cellModel.isOutgoing(ownerId: self.chatConfiguration.imOwnerId) {
            dataContentStatusView.setBackgroundImage(self.chatConfiguration.chatMeBubbleImage.resizeImage(), for: .normal)
            dataContentStatusView.setBackgroundImage(self.chatConfiguration.chatMeHighlightedBubbleImage.resizeImage(), for: .highlighted)
        } else {
            dataContentStatusView.setBackgroundImage(self.chatConfiguration.chatOtherBubbleImage.resizeImage(), for: .normal)
            dataContentStatusView.setBackgroundImage(self.chatConfiguration.chatOtherHighlightedBubbleImage.resizeImage(), for: .highlighted)
        }
        
        updateVoiceLayout(cellModel)
        resetSubviewsFrame(cellModel: cellModel)
    }

    @nonobjc public override func didChangeMessageLayout(_ context: PTChatLayoutContext) {
        if let model = outputModel { updateVoiceLayout(model) }
    }

    private func updateVoiceLayout(_ model: PTChatListModel) {
        let size = chatConfiguration.contentSize(for: model, containerWidth: Self.adaptiveContainerWidth(for: contentView))
        dataContent.snp.remakeConstraints { make in
            if self.isMessageOnRight(model) {
                make.right.equalTo(self.userIcon.snp.left).offset(-PTChatBaseCell.dataContentUserIconInset)
            } else {
                make.left.equalTo(self.userIcon.snp.right).offset(PTChatBaseCell.dataContentUserIconInset)
            }
            make.top.equalTo(self.senderNameLabel.snp.bottom)
            make.size.equalTo(size)
        }
    }

    private func setupSubviews() {
        dataContent.addSubviews([playButton, durationLabel, progressView])
        playButton.snp.makeConstraints { make in
            make.size.equalTo(25)
            make.left.equalToSuperview().inset(7.5)
            make.centerY.equalToSuperview()
        }

        durationLabel.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(7.5)
            make.centerY.equalToSuperview()
        }

        progressView.snp.makeConstraints { make in
            make.left.equalTo(playButton.snp.right).offset(5)
            make.centerY.equalToSuperview()
            make.right.equalTo(durationLabel.snp.left).offset(-5)
        }
    }
    
    // 配置音频内容
    func configureContent(cellModel: PTChatListModel) {
        audioGeneration += 1
        Self.broker.cancel(audioToken)
        audioToken = nil
        let generation = audioGeneration
        progressTask?.cancel()
        progressTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        isPaused = false
        durationLoading = false
        audioCachePath = nil
        audioFileLease = nil
        audioDuration = 0
        progressView.progress = 0
        durationLabel.text = "0:00"
        var audioURL: URL?
        if let content = cellModel.msgContent as? String {
            audioURL = URL(string: content)
        } else if let url = cellModel.msgContent as? URL {
            audioURL = url
        }
        
        if let url = audioURL {
            durationLoading = true
            updateResourceState(.loading)
            durationLabel.text = "…"
            durationLabel.accessibilityLabel = nil
            audioToken = Self.broker.request(key: url.absoluteString, start: { finish in
                PTAudioService.shared.fetchLeasedDuration(for: url, completion: { duration, lease in
                    finish(lease.map { AudioInfo(duration: duration, lease: $0) })
                })
                // The shared audio service cannot cancel an individual subscriber.
                return nil
            }, completion: { [weak self] info in
                guard let self, self.audioGeneration == generation else { return }
                self.audioToken = nil
                self.durationLoading = false
                self.audioDuration = info?.duration ?? 0
                self.audioFileLease = info?.lease
                self.audioCachePath = info?.lease.url
                self.durationLabel.text = info.map { $0.duration.floatToPlayTimeString() } ?? "—"
                self.durationLabel.accessibilityLabel = info == nil ? "Audio unavailable" : self.durationLabel.text
                self.updateResourceState(info == nil ? .failed : .ready)
                if self.playAfterLoad, let url = info?.lease.url {
                    self.playAfterLoad = false
                    self.startAudioPlayback(from: url)
                } else if info == nil {
                    self.playAfterLoad = false
                    self.playButton.isSelected = false
                }
            })
        } else { updateResourceState(.failed) }
    }

    @discardableResult public override func retryResourceLoad() -> Bool {
        guard resourceState == .failed || resourceState == .cancelled, let model = outputModel else { return false }
        configureContent(cellModel: model)
        return true
    }

    public override func didEndMessageDisplay() {
        guard chatConfiguration.stopVoiceOnEndDisplay else { return }
        audioGeneration += 1
        Self.broker.cancel(audioToken)
        audioToken = nil
        durationLoading = false
        stopPlaying()
        audioCachePath = nil
        audioFileLease = nil
        if resourceState == .loading || resourceState == .ready {
            updateResourceState(.cancelled)
        }
    }

    public override func willDisplayMessage() {
        if resourceState == .cancelled, let model = outputModel { configureContent(cellModel: model) }
    }

    // 播放音频
    func startAudioPlayback(from url: URL) {
        if self.isPaused {
            self.audioPlayer?.play()
            self.isPaused = false
            if audioPlayer?.isPlaying == true {
                self.startTimerProgres()
            }
        } else {
            self.playAudio(at: url)
            if audioPlayer != nil {
                self.startTimerProgres()
            } else {
                playButton.isSelected = false
            }
        }
    }

    // 暂停音频
    func pauseAudioPlayback() {
        progressTask?.cancel()
        progressTask = nil
        audioPlayer?.pause()
        isPaused = audioPlayer != nil
    }

    // 播放音频文件
    private func playAudio(at url: URL) {
        guard let player = try? AVAudioPlayer(contentsOf: url) else {
            audioPlayer = nil
            isPaused = false
            return
        }
        audioPlayer = player
        player.delegate = self
        player.play()
    }
    
    func startTimerProgres() {
        progressTask?.cancel()
        progressTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let player = self.audioPlayer, player.isPlaying else { return }
                self.updateProgress()
                do {
                    try await Task.sleep(nanoseconds: 100_000_000)
                } catch {
                    return
                }
            }
        }
    }
    
    // 更新进度条
    @objc func updateProgress() {
        guard let player = audioPlayer else { return }
        guard player.duration.isFinite, player.duration > 0 else {
            progressView.progress = 0
            return
        }
        progressView.progress = Float(min(max(player.currentTime / player.duration, 0), 1))
        durationLabel.text = player.currentTime.float.floatToPlayTimeString()
    }

    func stopPlaying() {
        playAfterLoad = false
        progressTask?.cancel()
        progressTask = nil
        audioPlayer?.stop()
        progressView.progress = 0
        playButton.isSelected = false
        audioPlayer = nil
        durationLabel.text = self.audioDuration.floatToPlayTimeString()
        isPaused = false
    }
}

extension PTChatVoiceCell: @MainActor AVAudioPlayerDelegate {
    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if audioPlayer === player { stopPlaying() }
    }
    
    public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        if audioPlayer === player { stopPlaying() }
    }
}
