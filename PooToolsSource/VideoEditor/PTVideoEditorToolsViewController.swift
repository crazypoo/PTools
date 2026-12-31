//
//  PTVideoEditorToolsViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 11/12/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
// AVFoundation editor objects are retained and used on the MainActor;
// asynchronous export helpers use explicit system compatibility boxes.
@preconcurrency import AVFoundation
import SnapKit
import Harbeth
import Photos
#if SWIFT_PACKAGE
import ptools
import PToolsSymbols
import PooToolsHarbethKit
import PooToolsHud
import PooToolsLoading
#endif

private func ptVideoEditorNanoseconds(for interval: TimeInterval) -> UInt64? {
#if canImport(PToolsCore)
    return PTTimeSchedulerDuration.nanoseconds(for: interval)
#else
    guard interval.isFinite, interval >= 0 else { return nil }
    let raw = interval * 1_000_000_000
    guard raw.isFinite, raw >= 0 else { return nil }
    return raw >= Double(UInt64.max) ? UInt64.max : UInt64(raw.rounded(.down))
#endif
}

public let OutputFilePath = FileManager.pt.DocumentsDirectory() + "/AudioEditor"

/// 基于 Swift Actor 的现代化防抖器，保证高并发下的线程安全
public actor PTDebouncer {
    private var currentTask: Task<Void, Never>?
    private let delay: TimeInterval

    /// 初始化防抖器
    /// - Parameter delay: 延迟执行的时间（秒）
    public init(delay: TimeInterval) {
        self.delay = delay
    }

    /// 提交需要防抖执行的任务
    /// 如果在延迟时间内再次调用，之前的任务将被取消
    public func debounce(action: @escaping @Sendable () async -> Void) {
        // 取消之前还没来得及执行的旧任务
        currentTask?.cancel()

        guard let nanoseconds = ptVideoEditorNanoseconds(for: delay) else {
            currentTask = nil
            return
        }
        
        // 创建新的等待任务
        currentTask = Task {
            do {
                // 等待指定的延迟时间 (将秒转换为纳秒)
                try await Task.sleep(nanoseconds: nanoseconds)
                
                // 如果在等待期间任务没有被取消，则执行真正的操作
                guard !Task.isCancelled else { return }
                
                await action()
            } catch {
                // Task.sleep 被取消时会抛出 CancellationError，这里直接忽略即可
            }
        }
    }
}

extension UIImage {
    func rotate(radians: Float) -> UIImage? {
        var newSize = CGRect(origin: .zero, size: self.size).applying(CGAffineTransform(rotationAngle: CGFloat(radians))).size
        newSize.width = floor(newSize.width)
        newSize.height = floor(newSize.height)
        guard newSize.width > 0, newSize.height > 0,
              newSize.width.isFinite, newSize.height.isFinite,
              newSize.width * newSize.height <= 16_777_216 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = self.scale.isFinite && self.scale > 0 ? self.scale : 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: newSize, format: format).image { context in
            context.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            context.cgContext.rotate(by: CGFloat(radians))
            self.draw(in: CGRect(x: -self.size.width / 2,
                                 y: -self.size.height / 2,
                                 width: self.size.width,
                                 height: self.size.height))
        }
    }
}

class PTCropDimView: UIView {
    private var path: CGPath?

    init() {
        super.init(frame: .zero)
        self.isUserInteractionEnabled = false
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
    }

    func mask(_ path: CGPath, duration: TimeInterval, animated: Bool) {
        self.path = path
        if let mask = self.layer.mask as? CAShapeLayer {
            mask.removeAllAnimations()
            if animated {
                let animation = CABasicAnimation(keyPath: "path")
                animation.delegate = self
                animation.fromValue = mask.path
                animation.toValue = path
                animation.byValue = path
                animation.timingFunction = CAMediaTimingFunction(name: CAMediaTimingFunctionName.easeInEaseOut)
                animation.isRemovedOnCompletion = false
                animation.fillMode = .forwards
                animation.duration = duration
                mask.add(animation, forKey: "path")
            } else {
                mask.path = path
            }
        } else {
            let maskLayer = CAShapeLayer()
            maskLayer.fillRule = CAShapeLayerFillRule.evenOdd
            maskLayer.backgroundColor = UIColor.clear.cgColor
            maskLayer.path = path
            self.layer.mask = maskLayer
        }
    }
}

extension PTCropDimView:@MainActor CAAnimationDelegate {
    public func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {
        guard let path = self.path else { return }
        if let mask = self.layer.mask as? CAShapeLayer {
            mask.removeAllAnimations()
            mask.path = path
        }
    }
}

@objcMembers
public class PTVideoEditorToolsViewController: PTBaseViewController, PTMediaInvalidating {
    // 创建一个 0.3 秒延迟的防抖器
    private let reloadDebouncer = PTDebouncer(delay: 0.3)
    // 用于管理和释放播放进度的监听器，防止 CPU 泄漏
    private var timeObserverToken: Any?
    // 新增：将视频转换器提升为实例变量，方便全局控制（如取消导出、清理缓存）
    private var videoConverter: VideoConverter?

    // 拖拽时间轴专用的极速抽帧器
    private var scrubImageGenerator: AVAssetImageGenerator?
    
    // 记录当前的抽帧任务，以便快速拖动时随时取消旧任务
    private var scrubTask: Task<Void, Never>?
    private var timelineTask: Task<Void, Never>?
    private var timelineGeneration: UInt64 = 0

    // 导出任务只允许同时存在一个，避免重复写入同一个编辑流程。
    private var exportTask: Task<Void, Never>?
    private var currentExporter: Exporter?
    private var isClosingEditor = false

    var hudToHide: PTHudView? = nil

    public var onEditCompleteHandler:((URL)->Void)?
    public var onlyOutput:Bool = false
    
    lazy var dismissButtonItem:PTBaseButton = {
        let image = PTVideoEditorConfig.share.dismissImage
        let buttonItem = PTBaseButton(type: .custom)
        buttonItem.setImage(image, for: .normal)
        buttonItem.addActionHandlers { [weak self] sender in
            guard let self = self else { return }
            self.c7Player?.pause()
            self.cancelCurrentExport()
            self.closeEditor()
        }
        buttonItem.bounds = CGRect(origin: .zero, size: .init(width: PTAppBaseConfig.share.navBarButtonSize, height: PTAppBaseConfig.share.navBarButtonSize))
        return buttonItem
    }()
    
    lazy var doneButtonItem:PTBaseButton = {
        let image = PTVideoEditorConfig.share.doneImage
        let buttonItem = PTBaseButton(type: .custom)
        buttonItem.setImage(image, for: .normal)
        buttonItem.addActionHandlers { [weak self] sender in
            PTGCDManager.shared.runOnMain { [weak self] in
                guard let self = self else { return }
                self.beginExport()
            }
        }
        buttonItem.bounds = CGRect(origin: .zero, size: .init(width: PTAppBaseConfig.share.navBarButtonSize, height: PTAppBaseConfig.share.navBarButtonSize))
        return buttonItem
    }()
    
    fileprivate let videoAsset: PHAsset
    fileprivate let videoAVAsset: AVAsset
    var c7Player: C7CollectorVideo?
    
    lazy var imageContent:UIView = {
        let view = UIView()
        return view
    }()
    
    lazy var originImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        return imageView
    }()
    
    lazy var originFilterImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.isHidden = true
        imageView.clipsToBounds = true
        return imageView
    }()

    
    fileprivate var avPlayer: AVPlayer?
    fileprivate var avPlayerItem: AVPlayerItem?
    var assetAspectRatio: CGFloat {
        get async {
            do {
                // 1. 异步获取视频轨道 (iOS 16+)
                guard let asset = avPlayerItem?.asset else { return .zero }
                let tracks = try await asset.loadTracks(withMediaType: .video)
                guard let track = tracks.first else {
                    return .zero
                }
                
                // 🚀 2. Swift 6 结构化并发：让这两个耗时操作同时在后台发起，极大提升解析速度
                async let naturalSize = track.load(.naturalSize)
                async let preferredTransform = track.load(.preferredTransform)
                
                // 等待两个并发任务一起完成，然后计算实际渲染尺寸
                let assetSize = try await naturalSize.applying(preferredTransform)
                
                // 3. 防御性编程：严格避免除以 0 导致 App 崩溃 (产生 NaN)
                guard assetSize.height != 0 else {
                    return .zero
                }
                
                return abs(assetSize.width) / abs(assetSize.height)
                
            } catch {
                // Swift 6 强校验下，必须处理 try 抛出的异常
                PTNSLogConsole("⚠️ 获取视频宽高比失败: \(error.localizedDescription)")
                return .zero
            }
        }
    }
    
    //MARK: 播放按鈕
    lazy var playContent:UIView = {
        let view = UIView()
        return view
    }()
    
    var currentPlayTime:Float64 = 0
    var videoTime:Double = 0

    lazy var playerButton:PTActionLayoutButton = {
        let view = PTActionLayoutButton()
        view.progressLayerBorderColor = .clear
        view.layoutStyle = .image
        view.imageSize = CGSizeMake(25, 25)
        view.setImage(UIImage(.play.circleFill).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)), state: .normal)
        view.setImage(UIImage(.pause.circleFill).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)), state: .selected)
        view.isSelected = false
        view.midSpacing = 0
        view.addActionHandlers { [weak self] sender in
            guard let self = self else { return }
            guard let c7Player = self.c7Player, let avPlayer = self.avPlayer else {
                sender.isSelected = false
                return
            }
            sender.isSelected = !sender.isSelected
            
            if sender.isSelected {
                self.originFilterImageView.isHidden = true
                if self.currentFilter.type == .none {
                    c7Player.filters = []
                } else if let texture = PTHarBethFilter.overTexture(),
                          let filter = self.currentFilter.type.getFilterResult(texture: texture).filter {
                    c7Player.filters = [filter]
                }

                if self.currentPlayTime != 0  {
                    let cmTime = CMTimeMakeWithSeconds(self.currentPlayTime, preferredTimescale: Int32(NSEC_PER_MSEC))
                    avPlayer.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
                } else {
                    let startTimeSecond = self.videoTime * self.trimPositions.0
                    let startTime = CMTimeMakeWithSeconds(startTimeSecond, preferredTimescale: Int32(NSEC_PER_MSEC))
                    avPlayer.seek(to: startTime, toleranceBefore: .zero, toleranceAfter: .zero)
                }
                
                // 【核心优化 2】：在添加新监听器前，必须清除旧的监听器！
                if let token = self.timeObserverToken {
                    avPlayer.removeTimeObserver(token)
                    self.timeObserverToken = nil
                }
                
                let interval = CMTime(seconds: 1.0 / 30.0, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
                self.timeObserverToken = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
                    guard let self = self else { return }
                    Task { @MainActor in
                        self.currentPlayTime = CMTimeGetSeconds(time)
                        let formattedCurrentTime = self.currentPlayTime >= 3600 ?
                            DateComponentsFormatter.longDurationFormatter.string(from: self.currentPlayTime) ?? "" :
                            DateComponentsFormatter.shortDurationFormatter.string(from: self.currentPlayTime) ?? ""
                        self.currentTimeLabel.text = formattedCurrentTime
                        
                        self.updateScrollViewContentOffset(fractionCompleted: (self.currentPlayTime / self.videoTime))
                        
                        let endTimeSecond = self.videoTime * self.trimPositions.1
                        if self.currentPlayTime >= endTimeSecond {
                            c7Player.pause()
                            // 播放完毕，回到剪辑起点
                            self.currentPlayTime = self.videoTime * self.trimPositions.0
                            sender.isSelected = false
                            self.currentTimeLabel.text = "0:00"
                            self.updateScrollViewContentOffset(fractionCompleted: self.trimPositions.0)
                            
                            // 播放结束后移除监听器
                            if let token = self.timeObserverToken {
                                avPlayer.removeTimeObserver(token)
                                self.timeObserverToken = nil
                            }
                        }
                    }
                }
                c7Player.play()
            } else {
                self.c7Player?.pause()
                // 手动暂停时移除监听器
                if let token = self.timeObserverToken {
                    avPlayer.removeTimeObserver(token)
                    self.timeObserverToken = nil
                }
            }
        }
        return view
    }()
    
    lazy var muteButton:PTActionLayoutButton = {
        let view = PTActionLayoutButton()
        view.progressLayerBorderColor = .clear
        view.layoutStyle = .leftImageRightTitle
        view.imageSize = CGSizeMake(25, 25)
        view.setImage(UIImage(.speaker).withTintColor(PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)), state: .normal)
        view.setImage(UIImage(.speaker.zzz).withTintColor(.purple), state: .selected)
        view.isSelected = false
        view.isUserInteractionEnabled = true
        view.midSpacing = 0
        view.addActionHandlers { [weak self] sender in
            guard let self = self else { return }
            sender.isSelected = !sender.isSelected
            self.isMute = sender.isSelected
            self.avPlayer?.isMuted = self.isMute
        }
        return view
    }()
    
    var currentOutputType:PTConverterOptionOutputType = PTConverterOptionOutputType()
    
    var isOnlyAudio:Bool = false
    let outputTypes:[PTConverterOptionOutputType] = {
        
        /*
         视频
         */
        
        var mov = PTConverterOptionOutputType()
        mov.type = .mov
        
        var mp4 = PTConverterOptionOutputType()
        mp4.type = .mp4

        var m4v = PTConverterOptionOutputType()
        m4v.type = .m4v

        var gp = PTConverterOptionOutputType()
        gp.type = .mobile3GPP

        var gp2 = PTConverterOptionOutputType()
        gp2.type = .mobile3GPP2
        
        /*
         音频
         */
        
        var m4a = PTConverterOptionOutputType()
        m4a.type = .m4a

        var caf = PTConverterOptionOutputType()
        caf.type = .caf
        
        var wav = PTConverterOptionOutputType()
        wav.type = .wav
        
        var aiff = PTConverterOptionOutputType()
        aiff.type = .aiff
        
        var aifc = PTConverterOptionOutputType()
        aifc.type = .aifc
        
        var amr = PTConverterOptionOutputType()
        amr.type = .amr
        
//        let mp3 = PTConverterOptionOutputType()
//        mp3.type = .mp3
        
        var au = PTConverterOptionOutputType()
        au.type = .au
        
        var ac3 = PTConverterOptionOutputType()
        ac3.type = .ac3
        
        var eac3 = PTConverterOptionOutputType()
        eac3.type = .eac3

        return [mov,mp4,m4v,gp,gp2,m4a,caf,wav,aiff,aifc,amr/*,mp3*/,au,ac3,eac3]
    }()
    
    lazy var outputTypeButton:PTActionLayoutButton = {
        let view = PTActionLayoutButton()
        view.layoutStyle = .leftTitleRightImage
        view.imageSize = CGSizeMake(15, 15)
        view.normalTitle = currentOutputType.name
        view.normalTitleFont = .appfont(size: 14)
        view.normalTitleColor = .systemBlue
        view.midSpacing = 5
        view.normalImage = UIImage(.chevron.upChevronDown).withTintColor(.systemBlue)
        view.addActionHandlers { sender in
            let titles = self.outputTypes.map( { $0.name })
            
            UIAlertController.baseActionSheet(title: PTVideoEditorConfig.share.alertTitleOutputType,subTitle: String(format: PTVideoEditorConfig.share.alertTitleOutputTypeOption, self.currentOutputType.name), titles: titles) { sheet, index, title in
                self.currentOutputType = self.outputTypes[index]
                self.outputTypeButton.normalTitle = self.currentOutputType.name
                switch self.currentOutputType.type {
                case .mov,.mp4,.m4v,.mobile3GPP,.mobile3GPP2:
                    self.isOnlyAudio = false
                    self.muteButton.isUserInteractionEnabled = true
                    self.muteButton.isSelected = false
                default:
                    self.isOnlyAudio = true
                    self.muteButton.isSelected = false
                    self.muteButton.isUserInteractionEnabled = false
                }
                self.outputTypeButton.snp.updateConstraints { make in
                    make.width.equalTo(UIView.sizeFor(string: self.currentOutputType.name, font: .appfont(size: 14),height: 34).width + 25)
                }
            }
        }
        return view
    }()
        
    lazy var centerLine:UIView = {
        let view = UIView()
        view.backgroundColor = PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)
        return view
    }()

    lazy var currentTimeLabel:UILabel = {
        let label = UILabel()
        label.textAlignment = .right
        label.text = "0:00"
        label.font = PTVideoEditorConfig.share.videoTimeFont
        label.textColor = PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)
        return label
    }()

    lazy var videoTimeLabel:UILabel = {
        let label = UILabel()
        label.textAlignment = .left
        label.text = "0:00"
        label.font = PTVideoEditorConfig.share.videoTimeFont
        label.textColor = PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white)
        return label
    }()
    
    //MARK: 時間線
    var trimPositions: (Double, Double) = (0.0,1.0) {
        didSet {
            self.requestVideoAssetReload()
        }
    }
    
    var isSeeking: Bool = false {
        didSet {
            if isSeeking {
                if self.playerButton.isSelected {
                    self.playerButton.isSelected = false
                }
                self.c7Player?.pause()
            }
        }
    }
    
    var seekerValue: Double = 0.0
    
    lazy var timeLineContent:UIView = {
        let view = UIView()
        return view
    }()
    
    lazy var timeLineView:PTVideoEditorVideoTimeLineView = {
        let view = PTVideoEditorVideoTimeLineView()
        return view
    }()
    
    lazy var timeLineScroll:UIScrollView = {
        let view = UIScrollView()
        view.delegate = self
        view.showsVerticalScrollIndicator = false
        view.showsHorizontalScrollIndicator = false
        return view
    }()
    
    lazy var currentTimeLine:CALayer = {
        let layer = CALayer()
        layer.backgroundColor = PTDarkModeOption.colorLightDark(lightColor: .black, darkColor: .white).cgColor
        layer.cornerRadius = 1.0
        return layer
    }()


    //MARK: Bottom Control
    lazy var bottomContent:UIView = {
        let view = UIView()
        return view
    }()
    
    lazy var bottomControlModels:[PTVideoEditorToolsModel] = {
        let filterModel = PTVideoEditorToolsModel(videoControl: .filter)
        let speedModel = PTVideoEditorToolsModel(videoControl: .speed)
        let trimModel = PTVideoEditorToolsModel(videoControl: .trim)
        let cropModel = PTVideoEditorToolsModel(videoControl: .crop)
        let rotateModel = PTVideoEditorToolsModel(videoControl: .rotate)
//        let muteModel = PTVideoEditorToolsModel(videoControl: .mute)
        let presetsModel = PTVideoEditorToolsModel(videoControl: .presets)
//        let rewriteModel = PTVideoEditorToolsModel(videoControl: .rewrite)
        return [filterModel,speedModel,trimModel,cropModel,rotateModel/*,muteModel*/,presetsModel/*,rewriteModel*/]
    }()
    
    lazy var bottomControlCollection:PTCollectionView = {
        let collectionConfig = PTCollectionViewConfig()
        collectionConfig.viewType = .Custom
        
        let view = PTCollectionView(viewConfig: collectionConfig)
        view.registerClassCells(classs: [PTVideoEditorToolsCell.ID:PTVideoEditorToolsCell.self])
        view.customerLayout = { sectionIndex,sectionModel in
            var bannerGroupSize : NSCollectionLayoutSize
            var customers = [NSCollectionLayoutGroupCustomItem]()
            let groupH:CGFloat = 60
            let screenW:CGFloat = self.bottomContent.frame.size.width
            let cellHeight:CGFloat = groupH
            let cellWidth:CGFloat = 85
            var itemOriginalX:CGFloat = 0
            if CGFloat(self.bottomControlModels.count) * cellWidth >= screenW {
                itemOriginalX = 0
            } else {
                itemOriginalX = (screenW - CGFloat(self.bottomControlModels.count) * cellWidth) / 2
            }
            var groupW:CGFloat = itemOriginalX
            sectionModel.rows?.enumerated().forEach { (index,model) in
                let cellHeight:CGFloat = cellHeight
                let customItem = NSCollectionLayoutGroupCustomItem(frame: CGRect(x: groupW, y: 0, width: cellWidth, height: cellHeight), zIndex: 1000+index)
                customers.append(customItem)
                groupW += cellWidth
                if index == (self.bottomControlModels.count - 1) {
                    groupW += itemOriginalX
                }
            }
            bannerGroupSize = NSCollectionLayoutSize(widthDimension: NSCollectionLayoutDimension.absolute(groupW), heightDimension: NSCollectionLayoutDimension.absolute(groupH))
            return NSCollectionLayoutGroup.custom(layoutSize: bannerGroupSize, itemProvider: { layoutEnvironment in
                customers
            })
        }
        view.cellInCollection = { collectionViews,sectionModel,indexPath in
            if let itemRow = sectionModel.rows?[indexPath.row],let cellModel = itemRow.dataModel as? PTVideoEditorToolsModel,let cell = collectionViews.dequeueReusableCell(withReuseIdentifier: itemRow.ID, for: indexPath) as? PTVideoEditorToolsCell {
                cell.configure(with: cellModel)
                return cell
            }
            return nil
        }
        view.collectionDidSelect = { collectionViews,sectionModel,indexPath in
            self.c7Player?.pause()
            self.playerButton.isSelected = false
            
            if let itemRow = sectionModel.rows?[indexPath.row],let cellModel = itemRow.dataModel as? PTVideoEditorToolsModel {
                switch cellModel.videoControl {
                case .speed:
                    let vc = PTVideoEditorToolsSpeedControl(speed: self.speed,typeModel: cellModel)
                    vc.speedHandler = { value in
                        self.speed = value
                    }
                    self.sheetPresent(vc: vc, size: 0.3)
                case .trim:
                    guard let asset = self.avPlayer?.currentItem?.asset else { return }
                    let vc = PTVideoEditorToolsTrimControl(trimPositions: self.trimPositions, asset: asset,typeModel: cellModel)
                    self.sheetPresent(vc: vc, size: 0.3)
                    vc.trimPosotionsHandler = { value in
                        self.trimPositions = value
                    }
                case .crop:
                    guard let sourceImage = self.originImageView.image,
                          let image = sourceImage.rotate(radians: Float(CGFloat(.pi/2 * self.rotate))) else { return }
                    
                    let vc = PTVideoEditorToolsCropControl(image: image)
                    vc.cropImageHandler = { [weak self = self] returnedImageSize,cropFrame in
                        guard let self = self else { return }
                        PTGCDManager.shared.delayOnMain(time: 0.1) {
                            // 1. 获取 imageView 的容器尺寸和底层原始图片尺寸
                            let viewSize = self.originImageView.bounds.size
                            let originalImageSize = image.size
                            
                            // 2. 逆向计算 scaleAspectFit 模式下，画面在屏幕上的真实绘制区域（剔除上下/左右黑边）
                            let widthRatio = viewSize.width / originalImageSize.width
                            let heightRatio = viewSize.height / originalImageSize.height
                            let scale = min(widthRatio, heightRatio)
                            
                            let drawWidth = originalImageSize.width * scale
                            let drawHeight = originalImageSize.height * scale
                            let drawX = (viewSize.width - drawWidth) / 2.0
                            let drawY = (viewSize.height - drawHeight) / 2.0
                            
                            // 3. 将返回的裁剪框坐标，归一化为 0.0 ~ 1.0 的相对比例 (基于旋转后的图片)
                            let normalizedX = cropFrame.origin.x / returnedImageSize.width
                            let normalizedY = cropFrame.origin.y / returnedImageSize.height
                            let normalizedW = cropFrame.size.width / returnedImageSize.width
                            let normalizedH = cropFrame.size.height / returnedImageSize.height
                            
                            // 4. 【高阶算法】：根据当前的旋转角度，将坐标系反向推导回“未旋转”时的底层比例系
                            var originalNormX = normalizedX
                            var originalNormY = normalizedY
                            var originalNormW = normalizedW
                            var originalNormH = normalizedH
                            
                            let rotationIndex = Int(self.rotate) % 4
                            switch rotationIndex {
                            case 1: // 顺时针 90 度
                                originalNormX = normalizedY
                                originalNormY = 1.0 - normalizedX - normalizedW
                                originalNormW = normalizedH
                                originalNormH = normalizedW
                            case 2: // 顺时针 180 度
                                originalNormX = 1.0 - normalizedX - normalizedW
                                originalNormY = 1.0 - normalizedY - normalizedH
                            case 3: // 顺时针 270 度
                                originalNormX = 1.0 - normalizedY - normalizedH
                                originalNormY = normalizedX
                                originalNormW = normalizedH
                                originalNormH = normalizedW
                            default:
                                break
                            }
                            
                            // 5. 将还原后的真实比例，完美映射到 ImageView 剔除了黑边的绘制区域上
                            let frameX = drawX + (originalNormX * drawWidth)
                            let frameY = drawY + (originalNormY * drawHeight)
                            let frameWidth = originalNormW * drawWidth
                            let frameHeight = originalNormH * drawHeight
                            
                            // 6. 这个完美的绝对坐标系边界，直接赋值给 dimFrame！
                            self.dimFrame = CGRect(x: frameX, y: frameY, width: frameWidth, height: frameHeight)
                        }
                    }
                    let nav = PTBaseNavControl(rootViewController: vc)
                    nav.modalPresentationStyle = .fullScreen
                    self.present(nav, animated: false)

                case .rotate:
                    var transform = CGAffineTransform.identity
                    self.rotate += 1
                    if self.rotate == 4 {
                        self.rotate = 0
                        self.degree = 0
                    } else {
                        let rotateAngle = CGFloat(.pi / 2 * self.rotate)
                        transform = transform.rotated(by: rotateAngle)
                        self.degree = rotateAngle * 180 / .pi
                    }
                    self.originImageView.transform = transform
                case .mute:
                    if let cell = collectionViews.cellForItem(at: indexPath) as? PTVideoEditorToolsCell {
                        cell.buttonView.isSelected.toggle()
                        self.isMute.toggle()
                    }
                case .presets:
                    self.presentAction()
                case .filter:
                    let vc = PTVideoEditorFilterControl(currentImage: self.originFilterImageView, currentFilter: self.currentFilter, viewControl: cellModel)
                    vc.filterHandler = { filter in
                        self.currentFilter = filter
                    }
                    self.sheetPresent(vc: vc, size: 0.3)
                case .rewrite:
                    // 当前模块只支持生成新资源，覆盖源文件入口保持禁用。
                    break
                }
            }
        }
        return view
    }()
    
    func presentAction() {
        Task { @MainActor in
            guard let asset = self.avPlayer?.currentItem?.asset else { return }
            
            // 1. 获取系统底层支持的所有预设 (同步方法，瞬间返回)
            let allPresets = AVAssetExportSession.allExportPresets()
            
            // 🚀 2. 使用 Swift 6 的 TaskGroup 发起并发校验任务
            // 几十个预设同时去后台校验，而不是排队一个一个校验
            let compatiblePresets: [String] = await withTaskGroup(of: (String, Bool).self) { group in
                for preset in allPresets {
                    group.addTask {
                        // 异步检查该预设与当前 asset 的兼容性，outputFileType 传 nil 代表不限定特定输出格式
                        let isCompatible = await AVAssetExportSession.compatibility(
                            ofExportPreset: preset,
                            with: asset,
                            outputFileType: nil
                        )
                        return (preset, isCompatible)
                    }
                }
                
                // 收集所有校验结果通过 (isCompatible == true) 的预设
                var validPresets: Set<String> = []
                for await (preset, isCompatible) in group {
                    if isCompatible {
                        validPresets.insert(preset)
                    }
                }
                
                // 因为并发任务返回的顺序是随机的，我们使用 originally 的顺序进行一次 filter，保证菜单展示顺序不变
                return allPresets.filter { validPresets.contains($0) }
            }
            
            // 3. 所有预设并发校验瞬间完成后，展示 ActionSheet
            UIAlertController.baseActionSheet(title: PTVideoEditorConfig.share.alertTitleExportType,
                                              subTitle: String(format: PTVideoEditorConfig.share.alertTitleOutputTypeOption, self.presets),
                                              titles: compatiblePresets) { sheet, index, title in
                self.presets = title
            }
        }
    }
    
    //MARK: 速度
    fileprivate var speed:Double = 1 {
        didSet {
            self.requestVideoAssetReload()
        }
    }
    
    //MARK: 旋轉
    fileprivate var rotate:Double = 0
    
    //MARK: 裁剪
    private let dimView: PTCropDimView = {
        let dimView = PTCropDimView()
        dimView.backgroundColor = UIColor(white: 0/255, alpha: 0.8)
        return dimView
    }()
    
    //MARK: Filter
    private var currentFilter: PTHarBethFilter = PTHarBethFilter.none {
        didSet {
            // 【优化点】：不再调用繁重的 reloadAsset()，而是直接作用于渲染器
            updateLiveFilters()
        }
    }
    
    /// 动态更新当前播放器的渲染滤镜
    private func updateLiveFilters() {
        guard let c7Player = self.c7Player else { return }
        
        // 1. 处理无滤镜情况
        if currentFilter.type == .none {
            c7Player.filters = []
            // 同步更新预览图（非播放状态下）
            self.originFilterImageView.image = self.originImageView.image
            self.originFilterImageView.isHidden = true
            return
        }
        
        // 2. 获取滤镜实例（确保 Harbeth 的 Metal 纹理正常）
        guard let texture = PTHarBethFilter.overTexture(),
              let filterResult = currentFilter.type.getFilterResult(texture: texture).filter,
              let sourceImage = self.originImageView.image else { return }
        // 【核心实现】：直接替换渲染器的滤镜链，无需重启播放器
        c7Player.filters = [filterResult]

        // 3. 如果当前没有在播放，手动触发一次静态帧渲染更新预览
        if !playerButton.isSelected {
            // 利用 Harbeth 直接处理静态图显示效果
            let dest = HarbethIO(element: sourceImage, filters: [filterResult])
            if let output = try? dest.output() {
                self.originFilterImageView.image = output
                self.originFilterImageView.isHidden = false
            }
        }
    }

    var videoRect: CGRect {
        if self.degree == 0 || self.degree == 180 {
            return self.originImageView.frame
        } else if self.degree == 90 || self.degree == 270 {
            return CGRect(x: self.originImageView.frame.origin.y,
                          y: self.originImageView.frame.origin.x,
                          width: self.originImageView.bounds.height,
                          height: self.originImageView.bounds.width)
        } else {
            return .zero
        }
    }
    
    var degree: CGFloat = 0 {
        didSet {
            let dimFrame = self.dimFrame
            self.dimFrame = dimFrame
        }
    }

    var dimFrame: CGRect? = nil {
        didSet {
            guard let dimFrame = dimFrame else {
                self.dimView.isHidden = true
                return
            }
            
            // 【优化点】：使用 UIBezierPath 的 evenOdd 规则
            // 确保在旋转 transform 作用下，路径依然能正确扣空
            let maskPath = self.calculateMaskPath(with: dimFrame)
            
            // 调用之前定义的 mask 方法（带动画能力）
            self.dimView.mask(maskPath, duration: 0.25, animated: true)
            self.dimView.isHidden = false
        }
    }
    
    //MARK: 靜音
    fileprivate var isMute:Bool = false
    
    //MARK: 输出清晰度
    fileprivate var presets:String = AVAssetExportPresetHighestQuality

    private struct ExportConfiguration {
        let converterOption: ConverterOption
        let outputType: PTConverterOptionOutputType
        let isOnlyAudio: Bool
        let onlyOutput: Bool
        let filterType: PTHarBethFilter.FiltersTool
    }

    private func makeExportConfiguration() -> ExportConfiguration {
        ExportConfiguration(converterOption: makeConverterOption(),
                            outputType: currentOutputType,
                            isOnlyAudio: isOnlyAudio,
                            onlyOutput: onlyOutput,
                            filterType: currentFilter.type)
    }

    private func showExportHUD() {
        guard hudToHide == nil else { return }
        let hudConfig = PTHudConfig.share
        hudConfig.hudColors = [.gray, .gray]
        hudConfig.lineWidth = 4
        let hud = PTHudView()
        hudToHide = hud
        hud.hudShow()
    }

    private func hideExportHUD() {
        hudToHide?.hide(completion: nil)
        hudToHide = nil
    }

    private func beginExport() {
        guard exportTask == nil, !isClosingEditor else { return }

        c7Player?.pause()
        removeTimeObserver()
        originImageView.clearProgressLayer()
        originFilterImageView.clearProgressLayer()
        doneButtonItem.isUserInteractionEnabled = false
        bottomContent.isUserInteractionEnabled = false
        playContent.isUserInteractionEnabled = false
        timeLineContent.isUserInteractionEnabled = false
        showExportHUD()

        let configuration = makeExportConfiguration()
        exportTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performExport(configuration: configuration)
        }
    }

    private func cancelCurrentExport() {
        exportTask?.cancel()
        currentExporter?.cancel()
        videoConverter?.restore(cleanupDisk: true)
        scrubTask?.cancel()
    }

    private func cancelTimelineTask() {
        timelineGeneration &+= 1
        timelineTask?.cancel()
        timelineTask = nil
    }

    // English: Release playback, observers, scrub work, and export resources in one idempotent operation.
    // Español: Libera reproducción, observadores, tareas de búsqueda y exportación en una operación idempotente.
    // 中文：通过一个幂等入口释放播放、观察者、拖动取帧任务和导出资源。
    public func invalidate() {
        cancelTimelineTask()
        cancelCurrentExport()
        removeTimeObserver()
        c7Player?.pause()
        avPlayer?.pause()
        scrubImageGenerator?.cancelAllCGImageGeneration()
        scrubImageGenerator = nil
        hideExportHUD()
    }

    private func performExport(configuration: ExportConfiguration) async {
        var cleanupURLs = Set<URL>()

        defer {
            currentExporter = nil
            exportTask = nil
            cleanupURLs.forEach { _ = FileManager.pt.removefile(filePath: $0.path) }
            if !isClosingEditor {
                doneButtonItem.isUserInteractionEnabled = true
                bottomContent.isUserInteractionEnabled = true
                playContent.isUserInteractionEnabled = true
                timeLineContent.isUserInteractionEnabled = true
                hideExportHUD()
            }
        }

        do {
            let convertedURL = try await setOutPutAsync(options: configuration.converterOption)
            cleanupURLs.insert(convertedURL)
            try Task.checkCancellation()

            var resultURL = convertedURL
            if !configuration.isOnlyAudio, configuration.filterType != .none {
                let outputURL = URL(fileURLWithPath: FileManager.pt.DocumentsDirectory())
                    .appendingPathComponent("PTVideoEditor_\(UUID().uuidString).\(configuration.outputType.name)")
                cleanupURLs.insert(outputURL)
                resultURL = try await harbethExportAsync(sourceURL: convertedURL,
                                                         outputURL: outputURL,
                                                         filterType: configuration.filterType)
            }

            if !configuration.isOnlyAudio {
                try await validateExportedVideo(at: resultURL)
            }
            try Task.checkCancellation()

            if configuration.isOnlyAudio || configuration.onlyOutput {
                cleanupURLs.remove(resultURL)
                hideExportHUD()
                closeEditor { [weak self] in
                    self?.onEditCompleteHandler?(resultURL)
                }
            } else {
                try await saveToAlbumAsync(outputURL: resultURL)
                hideExportHUD()
                closeEditor {
                    PTAlertTipsViewController.tipsAlertShow(title: "",
                                                            subtitle: PTVideoEditorConfig.share.alertTitleSaveDone,
                                                            icon: .Done)
                }
            }
        } catch is CancellationError {
            // 用户主动退出时不再显示错误提示。
        } catch {
            guard !isClosingEditor else { return }
            hideExportHUD()
            originImageView.clearProgressLayer()
            originFilterImageView.clearProgressLayer()
            PTAlertTipsViewController.tipsAlertShow(title: PTVideoEditorConfig.share.alertTitleOpps,
                                                    subtitle: error.localizedDescription.localized(),
                                                    icon: .Error)
        }
    }

    private func closeEditor(completion: (() -> Void)? = nil) {
        guard !isClosingEditor else { return }
        isClosingEditor = true
        removeTimeObserver()
        c7Player?.pause()

        if let navigationController,
           navigationController.presentingViewController != nil {
            navigationController.dismiss(animated: true, completion: completion)
        } else if presentingViewController != nil {
            dismiss(animated: true, completion: completion)
        } else if let navigationController {
            navigationController.popViewController(animated: true)
            completion?()
        } else {
            completion?()
        }
    }

    private func removeTimeObserver() {
        guard let token = timeObserverToken, let player = avPlayer else { return }
        player.removeTimeObserver(token)
        timeObserverToken = nil
    }

    deinit {
        PTNSLogConsole("🎬 PTVideoEditorToolsViewController 成功销毁并清理内存/磁盘", levelType: .info, loggerType: .media)
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard isBeingDismissed || isMovingFromParent || navigationController?.isBeingDismissed == true else { return }
        invalidate()
    }

    public override func preferredNavigationBarStyle() -> PTNavigationBarStyle {
        return .solid(.clear)
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        if !FileManager.pt.judgeFileOrFolderExists(filePath: OutputFilePath) {
            let result = FileManager.pt.createFolder(folderPath: OutputFilePath)
            if !result.isSuccess {
                PTNSLogConsole("創建失敗", levelType: .error,loggerType: .media)
            }
        }
        self.setCustomBackButtonView(self.dismissButtonItem)
        self.setCustomRightButtons(buttons: [self.doneButtonItem])
    }
    
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        PTNavigationBarManager.shared.restoreIfNeeded(for: self)
        PTGCDManager.shared.delayOnMain(time: 0.15, block: {
            self.changeStatusBar(type: PTDarkModeOption.isLight ? .Light : .Dark)
        })
    }
    
    public init(asset:PHAsset,avAsset:AVAsset) {
        videoAsset = asset
        videoAVAsset = avAsset
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func viewDidLoad() {
        super.viewDidLoad()
                
        self.setupAudioSession()
        self.setupLifecycleNotifications()

        view.addSubviews([imageContent,playContent,bottomContent,timeLineContent])
        imageContent.snp.makeConstraints { make in
            make.top.equalTo(self.view.safeAreaLayoutGuide.snp.top).offset(10)
            make.left.right.equalToSuperview()
            make.height.equalTo(self.imageContent.snp.width)
        }

        imageContent.addSubviews([originImageView])
        originImageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        originImageView.addSubviews([originFilterImageView,dimView])
        originFilterImageView.snp.makeConstraints { make in
            make.edges.equalTo(self.originImageView)
        }

        dimView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        dimFrame = nil
                
        playContent.snp.makeConstraints { make in
            make.top.equalTo(self.imageContent.snp.bottom).offset(7.5)
            make.left.right.equalToSuperview()
            make.height.equalTo(44)
        }
        
        playContentSet()
        
        bottomContent.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.height.equalTo(60)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
        }
        
        PTGCDManager.shared.delayOnMain(time: 0.35) {
            self.bottomContentSet()
        }
        
        timeLineContent.snp.makeConstraints { make in
            make.left.right.equalToSuperview()
            make.top.equalTo(self.playContent.snp.bottom)
            make.bottom.equalTo(self.bottomContent.snp.top)
        }
        
        timeLineContentSet()

        timelineGeneration &+= 1
        let generation = timelineGeneration
        timelineTask?.cancel()
        timelineTask = Task { @MainActor [weak self] in
            defer {
                if self?.timelineGeneration == generation {
                    self?.timelineTask = nil
                }
            }
            do {
                guard let self, !Task.isCancelled, self.timelineGeneration == generation else { return }
                let playerItem = AVPlayerItem(asset: self.videoAVAsset)
                let player = AVPlayer(playerItem: playerItem)
                self.avPlayerItem = playerItem
                self.avPlayer = player
                self.c7Player = C7CollectorVideo(player: player, delegate: self)

                self.videoTime = player.currentItem?.duration.seconds ?? 0.0
                self.videoTime = self.videoTime.isNaN ? 0.0 : self.videoTime
                let formattedDuration = self.videoTime >= 3600 ?
                    DateComponentsFormatter.longDurationFormatter.string(from: self.videoTime) ?? "" :
                    DateComponentsFormatter.shortDurationFormatter.string(from: self.videoTime) ?? ""
                self.videoTimeLabel.text = formattedDuration

                let timeLineViewRect = CGRect(x: 0, y: 0, width: self.timeLineContent.bounds.width, height: 64)
                let frameCount = await self.numberOfFrames(within: timeLineViewRect)
                let scale = max(self.viewIfLoaded?.window?.windowScene?.screen.scale
                                ?? self.traitCollection.displayScale,
                                1)
                let maximumSize = PTVideoTimelineRequestBudget.maximumSize(for: timeLineViewRect.size,
                                                                            scale: scale)
                
                let safeAsset = self.videoAVAsset
                // 【核心修改点】：统一调用封装好的 Service，默认限制了 maximumSize 保护内存
                let cgImages = try await PTVideoTimelineService.generateVideoTimeline(
                    for: safeAsset,
                    numberOfFrames: frameCount,
                    maximumSize: maximumSize
                )
                try Task.checkCancellation()
                guard self.timelineGeneration == generation else { return }
                
                let ratio = await self.assetAspectRatio
                self.timeLineScroll.contentSize = CGSize(width: self.view.bounds.width, height: 64.0)
                self.timeLineView.configure(with: cgImages, assetAspectRatio: ratio)
                self.updateScrollViewContentOffset(fractionCompleted: .zero)
                self.currentTimeLabel.text = "0:00"

                if let firstImage = cgImages.first {
                    self.originFilterImageView.image = UIImage(cgImage: firstImage)
                    self.originImageView.image = UIImage(cgImage: firstImage)
                }

                let width: CGFloat = 2.0
                let height: CGFloat = 160.0
                let x = self.timeLineContent.bounds.midX - width / 2
                let y = (self.timeLineContent.bounds.height - height) / 2
                self.currentTimeLine.frame = CGRect(x: x, y: y, width: width, height: height)
                
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.timelineGeneration == generation else { return }
                PTAlertTipsViewController.tipsAlertShow(title: "", subtitle: error.localizedDescription, icon: .Error)
            }
        }
    }
    
    func playContentSet() {
        playContent.addSubviews([playerButton,muteButton,centerLine,currentTimeLabel,videoTimeLabel,outputTypeButton])
        
        playerButton.snp.makeConstraints { make in
            make.size.equalTo(34)
            make.centerY.equalToSuperview()
            make.left.equalToSuperview().inset(10)
        }
        
        muteButton.snp.makeConstraints { make in
            make.size.centerY.equalTo(self.playerButton)
            make.left.equalTo(self.playerButton.snp.right).offset(10)
        }

        centerLine.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(12.5)
            make.width.equalTo(1.5)
            make.centerX.equalToSuperview()
        }
        
        outputTypeButton.snp.makeConstraints { make in
            make.height.equalTo(34)
            make.right.equalToSuperview().inset(10)
            make.centerY.equalToSuperview()
            make.width.equalTo(UIView.sizeFor(string: self.currentOutputType.name, font: .appfont(size: 14),height: 34).width + 25)
        }
        
        currentTimeLabel.snp.makeConstraints { make in
            make.right.equalTo(self.centerLine.snp.left).offset(-5)
            make.centerY.equalToSuperview()
            make.left.lessThanOrEqualTo(self.muteButton.snp.right).offset(10)
        }
        
        videoTimeLabel.snp.makeConstraints { make in
            make.left.equalTo(self.centerLine.snp.left).offset(5)
            make.centerY.equalToSuperview()
            make.right.lessThanOrEqualTo(self.outputTypeButton.snp.left).offset(-10)
        }
    }
    
    func timeLineContentSet() {
        timeLineContent.addSubviews([timeLineScroll])
        timeLineScroll.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        let horizontal = view.bounds.width / 2
        timeLineScroll.contentInset = UIEdgeInsets(top: 0, left: horizontal, bottom: 0, right: horizontal)
        
        timeLineScroll.addSubview(timeLineView)
        timeLineView.snp.makeConstraints { make in
            make.height.equalTo(64)
            make.width.equalTo(self.timeLineContent.snp.width)
            make.centerY.centerX.equalTo(timeLineScroll)
        }
        
        timeLineContent.layer.addSublayer(currentTimeLine)
    }
    
    func bottomContentSet() {
        bottomContent.addSubviews([bottomControlCollection])
        bottomControlCollection.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        
        var rows = [PTRows]()
        bottomControlModels.enumerated().forEach { index,value in
            let row = PTRows(ID:PTVideoEditorToolsCell.ID,dataModel: value)
            rows.append(row)
        }

        let sections = [PTSection(rows: rows)]
        bottomControlCollection.showCollectionDetail(collectionData: sections) { cView in
        }
    }
    
    public func videoEditorShow(vc:UIViewController) {
        let nav = PTBaseNavControl(rootViewController: self)
        nav.modalPresentationStyle = .fullScreen
        vc.present(nav, animated: true)
    }
    
    private func makeConverterOption() -> ConverterOption {
        var videoConverterCrop: ConverterCrop?

        if let dimFrame = dimFrame, let image = originImageView.image {
            let viewSize = originImageView.bounds.size
            let imageSize = image.size
            
            // 1. 计算 AspectFit 模式下的实际缩放比例
            let widthRatio = viewSize.width / imageSize.width
            let heightRatio = viewSize.height / imageSize.height
            let scale = min(widthRatio, heightRatio)
            
            // 2. 计算视频画面在 ImageView 中的真实物理绘制区域（剔除黑边）
            let drawWidth = imageSize.width * scale
            let drawHeight = imageSize.height * scale
            let drawX = (viewSize.width - drawWidth) / 2.0
            let drawY = (viewSize.height - drawHeight) / 2.0
            let displayRect = CGRect(x: drawX, y: drawY, width: drawWidth, height: drawHeight)
            
            // 3. 求交集：限制用户的裁剪框绝对不能超出视频的真实画面边界
            let actualCropFrame = dimFrame.intersection(displayRect)
            
            // 4. 坐标系平移：将相对于屏幕的 x, y 转换为相对于视频画面的 x, y
            if actualCropFrame.width > 0 && actualCropFrame.height > 0 {
                let relativeX = actualCropFrame.origin.x - displayRect.origin.x
                let relativeY = actualCropFrame.origin.y - displayRect.origin.y
                let relativeCropFrame = CGRect(x: relativeX, y: relativeY, width: actualCropFrame.width, height: actualCropFrame.height)
                
                // 5. 组装高精度 Crop 模型，contrastSize 必须是真实的绘制区域尺寸
                videoConverterCrop = ConverterCrop(frame: relativeCropFrame, contrastSize: displayRect.size)
            }
        }

        return ConverterOption(
            trimRange: trimPositions,
            convertCrop: videoConverterCrop,
            rotate: CGFloat(.pi/2 * self.rotate),
            quality: presets,
            isMute: self.isMute,
            speed: speed,
            outputModel: currentOutputType)
    }

    fileprivate func setOutPut(options: ConverterOption,
                                completion: @escaping @Sendable (URL?, Error?) -> Void) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.videoConverter = await VideoConverter(asset: self.videoAVAsset)
            self.videoConverter?.convert(options, progress: { [weak self] progress in
                Task { @MainActor [weak self] in
                    guard let self, !self.isClosingEditor else { return }
                    let value = progress ?? 0
                    let targetView = self.originFilterImageView.isHidden
                        ? self.originImageView
                        : self.originFilterImageView
                    targetView.layerProgress(value: value,
                                             borderWidth: PTVideoEditorConfig.share.outPutBorderWidth,
                                             borderColor: PTVideoEditorConfig.share.outPutBorderCorlor,
                                             showValueLabel: PTVideoEditorConfig.share.outPutProgressShowValueLabel,
                                             valueLabelFont: PTVideoEditorConfig.share.outPutProgressShowValueFont,
                                             valueLabelColor: PTVideoEditorConfig.share.outPutProgressShowValueColor)
                }
            }, completion: completion)
        }
    }
        
    fileprivate func setVideoAsset() async {
        let options = ConverterOption(
            trimRange: trimPositions,
            convertCrop: nil,
            rotate: 0,
            quality: presets,
            isMute: false,
            speed: speed)

        self.videoConverter = await VideoConverter(asset: self.videoAVAsset)
        guard let videoConverter = self.videoConverter else { return }

        let safePair: (AVMutableComposition, AVMutableVideoComposition)
        do {
            // 直接使用同一 MainActor 上的 async API，避免 AVFoundation 对象经过 Sendable continuation。
            safePair = try await videoConverter.convert(options)
        } catch {
            PTNSLogConsole("视频资源重建失败：\(error.localizedDescription)", levelType: .error, loggerType: .media)
            return
        }
        
        let playerItem = AVPlayerItem(asset: safePair.0)
        playerItem.videoComposition = safePair.1
        self.avPlayerItem = playerItem
        
        let generator = AVAssetImageGenerator(asset: safePair.0)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: 600, height: 600)
        self.scrubImageGenerator = generator

        if self.avPlayer == nil {
            let player = AVPlayer(playerItem: playerItem)
            self.avPlayer = player
            self.c7Player = C7CollectorVideo(player: player, delegate: self)
        } else {
            self.avPlayer?.pause()
            self.avPlayer?.replaceCurrentItem(with: playerItem)
        }
        
        // 此处的闭包可以保留（如果你封装了 getVideoFirstImage），但整个流程已经是干净的了。
        playerItem.asset.getVideoFirstImage(maximumSize: CGSize(width: 600, height: 600)) { image in
            PTGCDManager.shared.runOnMain {
                self.originImageView.image = image
            }
        }
    }

    func reloadAsset() {
        timelineGeneration &+= 1
        let generation = timelineGeneration
        timelineTask?.cancel()
        timelineTask = Task { @MainActor [weak self] in
            defer {
                if self?.timelineGeneration == generation {
                    self?.timelineTask = nil
                }
            }
            do {
                try await Task.sleep(for: .milliseconds(350))
                guard let self, !Task.isCancelled, self.timelineGeneration == generation else { return }
            self.videoTime = self.avPlayer?.currentItem?.duration.seconds ?? 0.0
            self.videoTime = self.videoTime.isNaN ? 0.0 : self.videoTime
            let formattedDuration = self.videoTime >= 3600 ?
                DateComponentsFormatter.longDurationFormatter.string(from: self.videoTime) ?? "" :
                DateComponentsFormatter.shortDurationFormatter.string(from: self.videoTime) ?? ""
            self.videoTimeLabel.text = formattedDuration
            self.currentPlayTime = 0

                    let timeLineViewRect = CGRect(x: 0, y: 0, width: self.timeLineContent.bounds.width, height: 64)
                    let frameCount = await self.numberOfFrames(within: timeLineViewRect)
                    
                    // 【核心修改点】：再次统一调用 Service，注意这里的 asset 是 avPlayer 的 currentItem
                    guard let asset = self.avPlayer?.currentItem?.asset else { return }
                    let cgImages = try await PTVideoTimelineService.generateVideoTimeline(
                        for: asset,
                        numberOfFrames: frameCount,
                        maximumSize: PTVideoTimelineRequestBudget.maximumSize(
                            for: timeLineViewRect.size,
                            scale: max(self.viewIfLoaded?.window?.windowScene?.screen.scale
                                       ?? self.traitCollection.displayScale,
                                       1)
                        )
                    )
                    try Task.checkCancellation()
                    guard self.timelineGeneration == generation else { return }
                    
                    let ratio = await self.assetAspectRatio
                    self.timeLineScroll.contentSize = CGSize(width: self.view.bounds.width, height: 64.0)
                    self.timeLineView.configure(with: cgImages, assetAspectRatio: ratio)
                    self.updateScrollViewContentOffset(fractionCompleted: .zero)
                    
                    let width: CGFloat = 2.0
                    let height: CGFloat = 160.0
                    let x = self.timeLineContent.bounds.midX - width / 2
                    let y = (self.timeLineContent.bounds.height - height) / 2
                    self.currentTimeLine.frame = CGRect(x: x, y: y, width: width, height: height)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.timelineGeneration == generation else { return }
                PTAlertTipsViewController.tipsAlertShow(title: "", subtitle: error.localizedDescription, icon: .Error)
            }
        }
    }
    
    func sheetPresent(vc:UIViewController,size:CGFloat, options: PTSheetOptions? = nil,completion:PTActionTask? = nil,dismissPanGes:Bool = true) {
        let sheet = PTSheetViewController(controller: vc,sizes:[.percent(Float(size))],options: options,dismissPanGes: dismissPanGes)
        sheet.overlayColor = UIColor(white: 0, alpha: 0.25)
        sheet.dismissOnPull = false
        sheet.dismissOnOverlayTap = true
        sheet.hasBlurBackground = false
        sheet.shouldRecognizePanGestureWithUIControls = false
        sheet.allowPullingPastMinHeight = false
        sheet.allowPullingPastMaxHeight = false
        let currentVC = PTUtils.getCurrentVC()
        currentVC?.present(sheet, animated: true) {
            completion?()
        }
    }
}

//MARK: 視頻轉換
extension PTVideoEditorToolsViewController {
    func getURLForPHAsset(asset: PHAsset, completion: @escaping (URL?) -> Void) {
        PHImageManager.default().requestAVAsset(forVideo: asset, options: nil) { (avAsset, _, _) in
            guard let avURLAsset = avAsset as? AVURLAsset else {
                completion(nil)
                return
            }
            completion(avURLAsset.url)
        }
    }
}

//MARK: 實時圖像輸出
extension PTVideoEditorToolsViewController:@MainActor C7CollectorImageDelegate {
    public func preview(_ collector: C7Collector, fliter image: C7Image) {
        originImageView.image = image
    }
}

//MARK: 分拆視頻幀
fileprivate extension PTVideoEditorToolsViewController {
    func numberOfFrames(within bounds: CGRect) async -> Int {
        let ratio = await self.assetAspectRatio
        return PTVideoTimelineRequestBudget.frameCount(for: bounds, aspectRatio: ratio)
    }
}

//MARK: ScrollView Delegate
extension PTVideoEditorToolsViewController {
    func updateScrollViewContentOffset(fractionCompleted: Double) {
        guard timeLineScroll.contentSize.width > 0 else { return }
        let x = timeLineScroll.contentSize.width * CGFloat(fractionCompleted) - (timeLineScroll.contentSize.width / 2)
        let point = CGPoint(x: x, y: 0)
        timeLineScroll.setContentOffset(point, animated: false)
    }

    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        isSeeking = true
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        isSeeking = false
        seekToCurrentTimelinePosition()
    }

    public override func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        super.scrollViewDidEndDragging(scrollView, willDecelerate: decelerate)
        if !decelerate {
            isSeeking = false
            seekToCurrentTimelinePosition()
        }
    }

    private func seekToCurrentTimelinePosition() {
        guard timeLineScroll.contentSize.width > 0, videoTime > 0 else { return }
        let fraction = (timeLineScroll.contentOffset.x + timeLineScroll.contentSize.width / 2)
            / timeLineScroll.contentSize.width
        let clampedFraction = max(0, min(1, fraction))
        let time = CMTime(seconds: videoTime * Double(clampedFraction), preferredTimescale: 600)
        avPlayer?.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        scrubImageGenerator?.requestedTimeToleranceBefore = .zero
        scrubImageGenerator?.requestedTimeToleranceAfter = .zero
    }

    public override func scrollViewDidScroll(_ scrollView: UIScrollView) {
        super.scrollViewDidScroll(scrollView)
        guard scrollView.contentSize.width > 0 else { return }
        let presentValue = Double((scrollView.contentOffset.x + (scrollView.contentSize.width / 2)) / scrollView.contentSize.width)
        let clampedValue = max(0.0, min(1.0, presentValue))
        let current = Float64(videoTime * clampedValue)
        let cmTime = CMTimeMakeWithSeconds(current, preferredTimescale: Int32(NSEC_PER_SEC))
        self.currentPlayTime = CMTimeGetSeconds(cmTime)
        let formattedCurrentTime = self.currentPlayTime >= 3600 ?
            DateComponentsFormatter.longDurationFormatter.string(from: self.currentPlayTime) ?? "" :
            DateComponentsFormatter.shortDurationFormatter.string(from: self.currentPlayTime) ?? ""
        self.currentTimeLabel.text = formattedCurrentTime
        // 实时让播放器画面精准跟随手指！
        if self.isSeeking {
            // 拖动时合并请求，避免每个滚动事件都触发精确 seek 和抽帧。
            self.scrubTask?.cancel()
            self.scrubTask = Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(nanoseconds: 50_000_000)
                    guard let self, self.isSeeking else { return }
                    await self.avPlayer?.seek(to: cmTime,
                                       toleranceBefore: CMTime(value: 1, timescale: 30),
                                       toleranceAfter: CMTime(value: 1, timescale: 30))
                    self.scrubImageGenerator?.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 30)
                    self.scrubImageGenerator?.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
                    let cgImage = try await self.generateImageAsync(at: cmTime)
                    guard !Task.isCancelled, self.isSeeking else { return }
                    
                    let frameImage = UIImage(cgImage: cgImage)
                    
                    await MainActor.run {
                        // 1. 始终更新底层原始图
                        guard self.isSeeking else { return }
                        self.originImageView.image = frameImage
                        
                        // 2. 如果有滤镜，实时渲染到静态滤镜层
                        if self.currentFilter.type == .none {
                            self.originFilterImageView.isHidden = true
                        } else {
                            if let texture = PTHarBethFilter.overTexture(),
                               let filterResult = self.currentFilter.type.getFilterResult(texture: texture).filter {
                                let dest = HarbethIO(element: frameImage, filters: [filterResult])
                                if let output = try? dest.output() {
                                    self.originFilterImageView.image = output
                                    self.originFilterImageView.isHidden = false
                                }
                            }
                        }
                    }
                } catch {
                    // 抽帧被取消或失败，直接忽略
                }
            }
        }
    }
}

fileprivate extension PTVideoEditorToolsViewController {
    // 统一管理所有的视频重建请求
    private func requestVideoAssetReload() {
        Task {
            await reloadDebouncer.debounce { [weak self = self] in
                guard let self = self else { return }
                await self.setVideoAsset()
                await self.reloadAsset()
            }
        }
    }
}

private struct PTC7SafeBox:@unchecked Sendable {
    let filters: [C7FilterProtocol]
}

// MARK: - Modern Async Wrappers (现代化异步包装器)
fileprivate extension PTVideoEditorToolsViewController {
    
    /// 将第一阶段视频转换包装为 async。
    func setOutPutAsync(options: ConverterOption) async throws -> URL {
        return try await withCheckedThrowingContinuation { continuation in
            self.setOutPut(options: options) { url, error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else if let url = url {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: NSError(domain: "PTVideoEditor", code: 500, userInfo: [NSLocalizedDescriptionKey: "导出遇到未知错误"]))
                }
            }
        }
    }
    
    /// 将滤镜导出包装为 async，并使用独立的滤镜实例避免和播放器共享可变状态。
    func harbethExportAsync(sourceURL: URL,
                            outputURL: URL,
                            filterType: PTHarBethFilter.FiltersTool) async throws -> URL {
        guard let texture = PTHarBethFilter.overTexture(),
              let filter = filterType.getFilterResult(texture: texture).filter else {
            throw NSError(domain: "PTVideoEditor", code: 405, userInfo: [NSLocalizedDescriptionKey: "视频滤镜初始化失败"])
        }
        let safeBox = PTC7SafeBox(filters: [filter])
        let exporter = Exporter(provider: Exporter.Provider(with: sourceURL, to: outputURL))
        currentExporter = exporter

        return try await withCheckedThrowingContinuation { continuation in
            Task { @MainActor in
                await exporter.export(options: [.OptimizeForNetworkUse: true], filtering: { buffer in
                    let dest = HarbethIO(element: buffer, filters: safeBox.filters)
                    return try? dest.output()
                }, complete: { res in
                    switch res {
                    case .success(let finalURL):
                        continuation.resume(returning: finalURL)
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    }
                })
            }
        }
    }
    
    /// 校验导出文件，避免将空文件或无视频轨道的文件交给 PhotoKit。
    func validateExportedVideo(at outputURL: URL) async throws {
        guard FileManager.default.fileExists(atPath: outputURL.path),
              let attributes = try? FileManager.default.attributesOfItem(atPath: outputURL.path),
              let fileSize = attributes[.size] as? NSNumber,
              fileSize.int64Value > 0 else {
            throw NSError(domain: "PTVideoEditor", code: 503, userInfo: [NSLocalizedDescriptionKey: "导出文件为空或不存在"])
        }

        let asset = AVURLAsset(url: outputURL)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard !tracks.isEmpty else {
            throw NSError(domain: "PTVideoEditor", code: 504, userInfo: [NSLocalizedDescriptionKey: "导出文件没有视频轨道"])
        }
    }

    /// 使用统一媒体保存服务保存视频。
    func saveToAlbumAsync(outputURL: URL) async throws {
        return try await withCheckedThrowingContinuation { continuation in
            PTMediaSaveService.save(videoURL: outputURL) { result in
                switch result {
                case .success:
                    continuation.resume(returning: ())
                case .failure(let error):
                    continuation.resume(throwing: NSError(domain: "PTVideoEditor",
                                                          code: 502,
                                                          userInfo: [NSLocalizedDescriptionKey: error.localizedDescription]))
                }
            }
        }
    }
}

// MARK: - 裁剪坐标系转换优化
fileprivate extension PTVideoEditorToolsViewController {
    
    /// 根据当前视频旋转角度和裁剪框，生成遮罩路径
    /// - Parameter cropRect: 这里的 rect 是相对于视频原始画面（未旋转前）的比例坐标或像素坐标
    func calculateMaskPath(with cropRect: CGRect) -> CGPath {
        let path = UIBezierPath(rect: cropRect)
        path.append(UIBezierPath(rect: self.dimView.bounds))
        return path.cgPath
    }
    
    /// 包装 AVAssetImageGenerator 为 async，支持各版本 iOS
    func generateImageAsync(at time: CMTime) async throws -> CGImage {
        guard let generator = self.scrubImageGenerator else {
            throw NSError(domain: "PTVideoEditor", code: 404, userInfo: [NSLocalizedDescriptionKey: "抽帧器未就绪"])
        }
        
        let (cgImage, _) = try await generator.image(at: time)
        return cgImage
    }
}
