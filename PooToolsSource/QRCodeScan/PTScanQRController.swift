//
//  PTViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 23/2/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import SnapKit
import Photos

#if canImport(PToolsCore)
import PToolsCore
#endif

#if SWIFT_PACKAGE
import ptools
import PooToolsImagePicker
import PooToolsPhotoPicker
#endif

@MainActor
public class PTScanBarInfo: NSObject {
    
    /// 扫码界面的视图容器
    public var codeView: UIView = UIView()
    
    /// 解析出来的扫码结果字符串
    public var codeString: String = ""
    
    // 如果需要的话，我们可以添加一个便利的初始化方法
    public init(codeView: UIView? = nil, codeString: String = "") {
        self.codeView = codeView ?? UIView()
        self.codeString = codeString
        super.init()
    }
}

@objcMembers
public class PTScanQRConfig:NSObject {
    ///返回按鈕圖片
    open var backImage:UIImage = UIColor.randomColor.createImageWithColor().transformImage(size: CGSize(width: 44, height: 44))
    ///獲取相冊圖片
    open var photoImage:UIImage = UIColor.randomColor.createImageWithColor().transformImage(size: CGSize(width: 44, height: 44))
    ///電筒圖片
    open var flashImage:UIImage = UIColor.randomColor.createImageWithColor().transformImage(size: CGSize(width: 44, height: 44))
    open var flashImageSelected:UIImage = UIColor.randomColor.createImageWithColor().transformImage(size: CGSize(width: 44, height: 44))
    ///掃描線圖片
    open var scanLineImage:UIImage = UIColor.randomColor.createImageWithColor().transformImage(size: CGSize(width: 44, height: 44))
    ///點擊二維碼圖片
    open var qrCodeImage:UIImage = UIColor.randomColor.createImageWithColor().transformImage(size: CGSize(width: 44, height: 44))
    ///條形碼提示
    @MainActor open var barCodeTips:String = "PT Scan code".localized()
    ///取消按鈕名字
    @MainActor open var cancelButtonName:String = "PT Button cancel".localized()
    ///掃描二維碼後提示
    @MainActor open var scanedTips:String = "PT Scan tap".localized()
    ///是否可以掃二維碼
    open var canScanQR:Bool = true
    ///是否自动返回
    open var autoReturn:Bool = true
    ///是否跟随系统判断选择相册
    open var openAblumFollowSystem:Bool = true
    ///授權確定按鈕
    @MainActor open var authorizedDoneButton:String = "PT Setting".localized()
    ///授權取消按鈕
    @MainActor open var authorizedCancelButton:String = "PT Button cancel".localized()
    ///加載中
    @MainActor open var loadingTitle:String = "PT Alert Doning".localized()
}

public typealias PTQRCodeResultBlock = (_ result:String,_ error:NSError?) -> Void

private struct PTScanCGImageBox: @unchecked Sendable {
    let value: CGImage
}

private final class PTScanSessionResources: @unchecked Sendable {
    let session = AVCaptureSession()
    let queue = DispatchQueue(label: "camera.session.collector.metal")
    private let generationLock = NSLock()
    private var currentGeneration: UInt64 = 0
    private var isConfigured = false
    private var device: AVCaptureDevice?
    private var metadataOutput: AVCaptureMetadataOutput?
    private var videoDataOutput: AVCaptureVideoDataOutput?
    private var scansQRCode = true

    init() {
        session.sessionPreset = .hd1920x1080
    }

    func install(device: AVCaptureDevice,
                 metadataOutput: AVCaptureMetadataOutput,
                 videoDataOutput: AVCaptureVideoDataOutput,
                 scansQRCode: Bool) {
        generationLock.lock()
        self.device = device
        self.metadataOutput = metadataOutput
        self.videoDataOutput = videoDataOutput
        self.scansQRCode = scansQRCode
        generationLock.unlock()
    }

    func setGeneration(_ generation: UInt64) {
        generationLock.lock()
        currentGeneration = generation
        generationLock.unlock()
    }

    private func owns(_ generation: UInt64) -> Bool {
        generationLock.lock()
        let result = currentGeneration == generation
        generationLock.unlock()
        return result
    }

    func configureAndStart(generation: UInt64) {
        guard owns(generation) else { return }
        guard let device, let metadataOutput, let videoDataOutput else { return }

        if !isConfigured {
            do {
                let input = try AVCaptureDeviceInput(device: device)
                guard session.canAddInput(input),
                      session.canAddOutput(metadataOutput),
                      session.canAddOutput(videoDataOutput) else {
                    PTNSLogConsole("PT Scan camera session cannot add input/output", levelType: .error, loggerType: .qrCode)
                    return
                }

                session.beginConfiguration()
                session.addInput(input)
                session.addOutput(metadataOutput)
                session.addOutput(videoDataOutput)
                metadataOutput.metadataObjectTypes = scansQRCode
                    ? [.qr, .ean13, .ean8, .code128]
                    : [.ean13, .ean8, .code128]
                session.commitConfiguration()
                isConfigured = true
            } catch {
                PTNSLogConsole(error.localizedDescription, levelType: .error, loggerType: .qrCode)
                return
            }
        }

        guard owns(generation), !session.isRunning else { return }
        session.startRunning()
    }

    func stop() {
        if session.isRunning {
            session.stopRunning()
        }
    }
}

@MainActor
private final class PTScanQRRefreshTimerProxy: NSObject {
    weak var owner: PTScanQRController?

    init(owner: PTScanQRController) {
        self.owner = owner
        super.init()
    }

    @objc func tick(_ timer: Timer) {
        owner?.beginRefreshUI()
    }
}

@objcMembers
@MainActor
public class PTScanQRController: PTBaseViewController {
    
    private let sessionResources = PTScanSessionResources()
    public var sessionQueue: DispatchQueue { sessionResources.queue }
    //MARK: 掃描回調
    ///掃描回調
    public var resultBlock:PTQRCodeResultBlock?
    
    private var scanningLineX: CGFloat { view.bounds.width * 0.05 }
    private var scanningLineY: CGFloat { view.bounds.height * 0.25 }
    private var scanningLineW: CGFloat { view.bounds.width * 0.9 }
    let scanningLineH:CGFloat = 12

    ///掃描線動畫時間,默認0.02秒
    private lazy var animationTimeInterval:TimeInterval = 0.02
    private lazy var layerArr = [PTScanBarInfo]()
    private lazy var barCodes = [[String:Any]]()
    ///是否打開手電筒
    private var torchOn:Bool = false
    ///首次進入,addTimer那裏不執行startSession的操作,不然容易和初始化的start重複導致多次start
    private var hasEntered:Bool = true
    private var isProcessingScanResult = false
    private var hasDeliveredScanResult = false
    private var pendingScanResultTask: Task<Void, Never>?
    private var pendingImageScanTask: Task<Void, Never>?
    private var scanGeneration: UInt64 = 0
    private var timer: Timer?
    private lazy var timerProxy = PTScanQRRefreshTimerProxy(owner: self)
    ///處理掃描線動畫
    private var flag = true
    private var qrCode:Bool = true
    private var viewConfig:PTScanQRConfig = PTScanQRConfig()

    //MARK: AVKit
    lazy var videoPreviewLayer : AVCaptureVideoPreviewLayer = {
        let layer = AVCaptureVideoPreviewLayer(session: self.session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = self.view.bounds
        return layer
    }()
    
    lazy var metadataOutput : AVCaptureMetadataOutput = {
        let output = AVCaptureMetadataOutput()
        output.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
        return output
    }()

    lazy var videoDataOutput : AVCaptureVideoDataOutput = {
        let output = AVCaptureVideoDataOutput()
        output.setSampleBufferDelegate(self, queue: DispatchQueue.main)
        return output
    }()
    
    lazy var session : AVCaptureSession = {
        sessionResources.session
    }()
    
    lazy var device:AVCaptureDevice = {
        let avDevice = AVCaptureDevice.default(for: .video)
        do {
            try avDevice?.lockForConfiguration()
            if avDevice!.isSmoothAutoFocusSupported {
                avDevice!.isSmoothAutoFocusEnabled = true
            }
            
            if avDevice!.isFocusModeSupported(.autoFocus) {
                avDevice!.focusMode = .autoFocus
            }
            
            if avDevice!.isExposureModeSupported(.continuousAutoExposure) {
                avDevice!.exposureMode = .continuousAutoExposure
            }
            
            if avDevice!.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                avDevice!.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            
            avDevice!.unlockForConfiguration()
        } catch {
            PTNSLogConsole(error.localizedDescription,levelType: .error,loggerType: .qrCode)
        }
        return avDevice!
    }()
    
    //MARK: 按鈕
    lazy var backBtn : PTActionLayoutButton = {
        let view = createButton(normalImage: self.viewConfig.backImage) { sender in
            self.removeTimer()
            self.returnFrontVC()
        }
        return view
    }()
    
    lazy var photosButton : PTActionLayoutButton = {
        let view = createButton(normalImage: self.viewConfig.photoImage) { sender in
            self.photosAction()
        }
        return view
    }()
    
    lazy var flashButton : PTActionLayoutButton = {
        let view = createButton(normalImage: self.viewConfig.flashImage, selectedImage: self.viewConfig.flashImageSelected) { sender in
            self.torchOn.toggle()
            if self.device.hasTorch {
                do {
                    try self.device.lockForConfiguration()
                    self.device.torchMode = self.torchOn ? .on : .off
                    sender.isSelected = self.torchOn
                    self.device.unlockForConfiguration()
                } catch {
                    PTNSLogConsole(error.localizedDescription,levelType: .error,loggerType: .qrCode)
                }
            }
        }
        return view
    }()
    
    //MARK: Label
    lazy var tipsLabel : UILabel = {
        let view = UILabel()
        view.text = self.viewConfig.barCodeTips
        view.font = .appfont(size: 16,bold: true)
        view.textAlignment = .center
        view.textColor = .white
        view.backgroundColor = UIColor(red: 54/255, green:  85/255, blue: 230/255, alpha: 0.2)
        return view
    }()
    
    //MARK: 圖片
    lazy var scanningLine : UIImageView = {
        let view = UIImageView()
        view.image = self.viewConfig.scanLineImage
        return view
    }()

    //MARK: 生命週期
    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        pt_prefersTabBarHidden = true
        configureNavigationBar(hidden: true)
        guard isViewLoaded else { return }
        hasDeliveredScanResult = false
        isProcessingScanResult = false
        addTimer()
        startScanAction { [weak self] in
            self?.scanSession()
        }
    }
    
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        changeStatusBar(type: .Dark)
        configureNavigationBar(hidden: true)
    }
    
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        advanceScanGeneration()
        pendingScanResultTask?.cancel()
        pendingScanResultTask = nil
        pendingImageScanTask?.cancel()
        pendingImageScanTask = nil
        configureNavigationBar(hidden: false)
        removeTimer()
    }
    
    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        changeStatusBar(type: .Auto)
        configureNavigationBar(hidden: false)
    }
    
    //MARK: 初始化
    ///初始化
    public init(viewConfig:PTScanQRConfig) {
        self.viewConfig = viewConfig
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        
        qrCode = self.viewConfig.canScanQR
        view.backgroundColor = .black
        
        var views = [UIView]()
        if deviceIsSimulator {
            views = [backBtn, photosButton]
        } else {
            if device.hasTorch {
                views = [backBtn, photosButton, flashButton]
            } else {
                views = [backBtn, photosButton]
            }
        }
        
        view.addSubviews(views)
        backBtn.snp.makeConstraints { make in
            make.width.height.equalTo(44)
            make.left.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
            make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
        }
        
        photosButton.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
            make.centerY.equalTo(self.backBtn)
            make.width.height.equalTo(self.backBtn)
        }
        
        if !deviceIsSimulator {
            if device.hasTorch {
                flashButton.snp.makeConstraints { make in
                    make.width.height.equalTo(self.backBtn)
                    make.centerX.equalToSuperview()
                    make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).inset(CGFloat.ScaleW(w: 10))
                }
            }
        }
        
        addTimer()
        startScanAction { [weak self] in
            self?.scanSession()
        }
    }
        
    func configureNavigationBar(hidden:Bool) {
        navigationController?.setNavigationBarHidden(hidden, animated: false)
    }
    
    func createButton(normalImage:UIImage,selectedImage:UIImage? = nil,action:@escaping PTControlTouchedBlock) -> PTActionLayoutButton {
        let view = PTActionLayoutButton()
        view.imageSize = CGSize(width: 24, height: 24)
        view.midSpacing = 0
        view.normalTitle = ""
        view.normalImage = normalImage
        if selectedImage != nil {
            view.selectedImage = selectedImage
        }
        view.addActionHandlers(handler: action)
        view.clearGlass = true
        return view
    }
    
    //MARK: 進入相冊
    func enterPhotos() {
        PTGCDManager.shared.delayOnMain(time: 0.1) { [weak self] in
            guard self != nil else { return }
            _ = Task { @MainActor [weak self] in
                guard let self else { return }
                if self.viewConfig.openAblumFollowSystem {
                    do {
                        let result = try await PTSystemMediaPicker.pick(.image)
                        guard let data = result.imageData, let image = UIImage(data: data) else {
                            PTNSLogConsole("系统相册返回的图片无法解码", levelType: .error, loggerType: .media)
                            return
                        }
                        self.findQR(inImage: image)
                    } catch let pickerError as PTSystemMediaPickerError {
                        PTNSLogConsole("打开系统相册失败: \(pickerError.localizedDescription)", levelType: .error, loggerType: .media)
                    } catch {
                        PTNSLogConsole("打开相册失败: \(error)")
                    }
                } else {
                    self.ptAblum()
                }
            }
        }
    }
    
    func ptAblum() {
        let config = PTMediaLibConfig.share
        config.allowSelectImage = true
        config.allowSelectVideo = false
        config.allowSelectGif = true
        config.maxSelectCount = 1
        config.maxVideoSelectCount = 1
        
        let vc = PTMediaLibViewController()
        vc.mediaLibShow()
        vc.selectImageBlock = { item,isOriginal in
            if let img = item.first?.image {
                Task { @MainActor in
                    self.findQR(inImage: img)
                }
            }
        }
    }
    
    //MARK: 點擊相冊按鈕動作
    func photosAction() {
        
        switch PTPermission.photoLibrary.status {
        case .notDetermined:
            let retry: @MainActor @Sendable () -> Void = { [weak self] in
                self?.photosAction()
            }
            PTPermission.photoLibrary.request {
                Task { @MainActor in
                    retry()
                }
            }
        case .authorized:
            enterPhotos()
        default:
            UIAlertController.base_alertVC(title:String.PhotoAuthorizationFail,msg:  String.authorizationSet(type: PTPermission.Kind.photoLibrary),okBtns: [viewConfig.authorizedDoneButton],cancelBtn: viewConfig.authorizedCancelButton.localized(),moreBtn: { index, title in
                PTOpenSystemFunction.openSystemFunction(config:  PTOpenSystemConfig())
            })
        }
    }
    
    //MARK: 檢測相機模塊
    func startScanAction(handle: @escaping @MainActor @Sendable () -> Void) {
        let failure: @MainActor @Sendable () -> Void = { [weak self] in
            self?.processResult(result: "", error: NSError(domain: "PT Setting reject camera".localized(), code: 501))
        }
        
        if let _ = AVCaptureDevice.default(for: .video) {
            switch PTPermission.camera.status {
            case .authorized:
                handle()
            case .notDetermined:
                PTPermission.camera.request {
                    Task { @MainActor in
                        switch PTPermission.camera.status {
                        case .authorized:
                            handle()
                        default:
                            failure()
                        }
                    }
                }
            case .denied:
                UIAlertController.base_alertVC(title:String.CameraAuthorizationFail,msg:  String.authorizationSet(type: PTPermission.Kind.camera),okBtns: [viewConfig.authorizedDoneButton],cancelBtn: viewConfig.authorizedCancelButton,moreBtn: { index, title in
                    PTOpenSystemFunction.openSystemFunction(config:  PTOpenSystemConfig())
                })
            case .notSupported:
                processResult(result: "",error: NSError(domain: "PT Setting camera no".localized(), code: 502))
            }
        }
    }
    
    //MARK: 開始掃描
    func scanSession() {
        let generation = scanGeneration
        sessionResources.install(device: device,
                                 metadataOutput: metadataOutput,
                                 videoDataOutput: videoDataOutput,
                                 scansQRCode: qrCode)
        sessionResources.queue.async { [sessionResources] in
            sessionResources.configureAndStart(generation: generation)
        }

        if videoPreviewLayer.superlayer == nil {
            view.layer.insertSublayer(videoPreviewLayer, at: 0)
        }

        if !qrCode, tipsLabel.superview == nil {
            view.addSubview(tipsLabel)
            tipsLabel.snp.makeConstraints { make in
                make.left.equalTo(self.backBtn.snp.right)
                make.right.equalTo(self.photosButton.snp.left)
                make.top.equalTo(view.safeAreaLayoutGuide.snp.top)
            }
        }
    }
    
    //MARK: 添加時間控制器
    func addTimer() {
        hasEntered = false

        if scanningLine.superview == nil {
            view.addSubview(scanningLine)
            scanningLine.snp.makeConstraints { make in
                make.left.equalToSuperview().inset(self.scanningLineX)
                make.top.equalToSuperview().inset(self.scanningLineY)
                make.width.equalTo(self.scanningLineW)
                make.height.equalTo(self.scanningLineH)
            }
        }
        timer?.invalidate()
        let timer = Timer(timeInterval: animationTimeInterval,
                          target: timerProxy,
                          selector: #selector(PTScanQRRefreshTimerProxy.tick(_:)),
                          userInfo: nil,
                          repeats: true)
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    
    //MARK: 移除時間控制器
    func removeTimer() {
        timer?.invalidate()
        timer = nil
        scanningLine.removeFromSuperview()
        sessionResources.queue.async { [sessionResources] in
            sessionResources.stop()
        }
    }

    @discardableResult
    private func advanceScanGeneration() -> UInt64 {
        scanGeneration &+= 1
        let generation = scanGeneration
        sessionResources.setGeneration(generation)
        sessionResources.queue.async { [sessionResources] in
            sessionResources.stop()
        }
        return generation
    }
    
    //MARK: 刷新掃描線動畫
    func beginRefreshUI() {
        var frame = scanningLine.frame
        if flag {
            frame.origin.y = scanningLineY
            flag = false
            UIView.animate(withDuration: animationTimeInterval) {
                frame.origin.y += 2
                self.scanningLine.frame = frame
            }
        } else {
            if scanningLine.frame.origin.y >= scanningLineY {
                let scanContentMaxY = view.frame.size.height - scanningLineY
                if self.scanningLine.frame.origin.y >= scanContentMaxY - 10 {
                    frame.origin.y = scanningLineY
                    scanningLine.frame = frame
                    flag = false
                } else {
                    UIView.animate(withDuration: animationTimeInterval) {
                        frame.origin.y += 2
                        self.scanningLine.frame = frame
                    }
                }
            } else {
                flag.toggle()
            }
        }
    }
    
    //MARK: 獲取二維碼數據後處理回調
    func processResult(result:String,error:NSError?) {
        guard !hasDeliveredScanResult else { return }
        hasDeliveredScanResult = true
        isProcessingScanResult = false
        pendingScanResultTask?.cancel()
        pendingScanResultTask = nil
        pendingImageScanTask?.cancel()
        pendingImageScanTask = nil
        advanceScanGeneration()
        PTNSLogConsole(result,levelType: PTLogMode,loggerType: .qrCode)
        resultBlock?(result,error)

        if viewConfig.autoReturn {
            Task { @MainActor in
                self.returnFrontVC()
                self.navigationController?.setNavigationBarHidden(false, animated: false)
            }
        }
    }

    private func processMetadataResult(result: String, error: NSError?) {
        guard !hasDeliveredScanResult else { return }
        processResult(result: result, error: error)
    }
    
    //MARK: 根據UIImage來查找QR code
    func findQR(inImage image:UIImage) {
        PTAlertTipsViewController.tipsAlertShow(title: "",subtitle: viewConfig.loadingTitle, icon: .Heart,style:.SupportVisionOS)
        let generation = advanceScanGeneration()
        pendingImageScanTask?.cancel()
        removeTimer()
        guard let cgImage = image.cgImage else {
            processResult(result: "", error: NSError(domain: "PT Scan no code".localized(), code: 500))
            return
        }
        let imageBox = PTScanCGImageBox(value: cgImage)
        let detectionTask = Task.detached(priority: .userInitiated) {
            let result = autoreleasepool {
                let detector = CIDetector(ofType: CIDetectorTypeQRCode,
                                          context: nil,
                                          options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
                return detector?.features(in: CIImage(cgImage: imageBox.value))
                    .compactMap { $0 as? CIQRCodeFeature }
                    .compactMap(\.messageString)
                    .first(where: { !$0.isEmpty })
            }
            return result
        }
        pendingImageScanTask = Task { @MainActor [weak self] in
            let result = await detectionTask.value
            guard !Task.isCancelled, let self, self.scanGeneration == generation else { return }
            self.processResult(result: result ?? "",
                               error: result == nil ? NSError(domain: "PT Scan no code".localized(), code: 500) : nil)
        }
    }
}

extension PTScanQRController:@MainActor AVCaptureMetadataOutputObjectsDelegate {
    func showMaskView(showTips:Bool) -> UIView {
        let maskView = UIView(frame: view.bounds)
        maskView.backgroundColor = UIColor(red: 0, green:  0, blue: 0, alpha: 0.6)
        if showTips {
            let cancel = UIButton(type: .custom)
            cancel.setTitleColor(.white, for: .normal)
            cancel.setTitle(viewConfig.cancelButtonName, for: .normal)
            cancel.addActionHandlers { sender in
                self.removeTimer()
                for layer in self.layerArr {
                    layer.codeView.removeFromSuperview()
                }
                self.layerArr.removeAll()
                self.isProcessingScanResult = false
                self.advanceScanGeneration()
                self.hasDeliveredScanResult = false
                self.pendingScanResultTask?.cancel()
                self.pendingScanResultTask = nil
                self.hasEntered = true
                self.addTimer()
                self.backBtn.isHidden = false
            }
            maskView.addSubview(cancel)
            cancel.snp.makeConstraints { make in
                make.left.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.height.equalTo(44)
                make.top.equalTo(maskView.safeAreaLayoutGuide.snp.top)
            }
            
            let tipsLabel = UILabel()
            tipsLabel.text = viewConfig.scanedTips
            tipsLabel.font = .appfont(size: 14,bold: true)
            tipsLabel.textAlignment = .center
            tipsLabel.textColor = .white
            maskView.addSubview(tipsLabel)
            tipsLabel.snp.makeConstraints { make in
                make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
                make.bottom.equalTo(maskView.safeAreaLayoutGuide.snp.bottom).inset(PTAppBaseConfig.share.defaultViewSpace)
            }
        }
        return maskView
    }
    
    func showCodeButton(bounds:CGRect,icon:Bool,codeString:String) -> UIButton {
        let btn = UIButton(type: .custom)
        btn.frame = bounds
        btn.backgroundColor = .clear
        btn.addActionHandlers { _ in
            self.processMetadataResult(result: codeString,error: nil)
        }
        
        if icon {
            btn.setImage(viewConfig.qrCodeImage, for: .normal)
            btn.layer.add(btnAnimation(), forKey: "scale-layer")
        }
        btn.layer.cornerRadius = 20
        btn.clipsToBounds = true
        btn.layer.borderColor = UIColor.white.cgColor
        btn.layer.borderWidth = 3
        return btn
    }
    
    func btnAnimation() -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: "transform.scale")
        animation.duration = 2.8
        animation.isRemovedOnCompletion = false
        animation.repeatCount = Float.infinity
        animation.fillMode = .forwards
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let value = NSNumber(floatLiteral: 1)
        let value2 = NSNumber(floatLiteral: 0.8)
        animation.values = [value,value2,value,value2,value,value,value,value]
        return animation
    }
    
    public func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !metadataObjects.isEmpty, !isProcessingScanResult, !hasDeliveredScanResult else { return }
        isProcessingScanResult = true

        let detectedCodes: [(bounds: CGRect, message: String)] = metadataObjects.compactMap { value in
            guard let code = videoPreviewLayer.transformedMetadataObject(for: value) as? AVMetadataMachineReadableCodeObject,
                  let message = code.stringValue,
                  !message.isEmpty else {
                return nil
            }
            return (code.bounds, message)
        }

        guard !detectedCodes.isEmpty else {
            processMetadataResult(result: "", error: NSError(domain: "PT Scan no code".localized(), code: 500))
            return
        }

        removeTimer()
        PTFeedbackCenter.shared.emit(.success)

        AudioServicesPlaySystemSound(1108)
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        
        let maskView = showMaskView(showTips: (detectedCodes.count > 1))
        maskView.alpha = 0
        view.addSubview(maskView)
        UIView.animate(withDuration: 0.6) {
            maskView.alpha = 1
        }
        
        let barInfo = PTScanBarInfo()
        barInfo.codeView = maskView
        barInfo.codeString = ""
        layerArr.append(barInfo)
        
        detectedCodes.forEach { code in
            let codeBtn = showCodeButton(bounds: code.bounds, icon: (detectedCodes.count > 1), codeString: code.message)
            view.addSubview(codeBtn)
            
            let barInfo = PTScanBarInfo()
            barInfo.codeView = codeBtn
            barInfo.codeString = code.message
            layerArr.append(barInfo)
        }
        
        backBtn.isHidden = true
        if detectedCodes.count == 1, let result = detectedCodes.first?.message {
            pendingScanResultTask?.cancel()
            let generation = scanGeneration
            pendingScanResultTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled, let self, self.scanGeneration == generation else { return }
                self.processMetadataResult(result: result,error: nil)
            }
        }
    }
}

extension PTScanQRController:AVCaptureVideoDataOutputSampleBufferDelegate {}
