//
//  PTCollectionView.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 15/10/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import SnapKit
#if SWIFT_PACKAGE
// English: Import the split Core target explicitly for semantic feedback in standalone SwiftPM builds.
// Español: Importa explícitamente el target Core dividido para la retroalimentación semántica en SwiftPM independiente.
// 中文：独立 SwiftPM 编译时，显式导入拆分后的 Core target 以使用语义反馈。
import PToolsCore
#endif
#if canImport(PToolsUIFoundation)
import PToolsUIFoundation
#endif
import Photos

private let kPTCollectionIndexViewAnimationDuration: Double = 0.25

private struct PTCollectionCellBindingReceipt {
    let sectionID: PTSectionIdentifier?
    let physicalRowID: PTRowIdentifier
    let logicalRowID: PTRowIdentifier
    let contentRevision: UInt64
    let reuseID: String
    let reuseSignature: String
    let generation: UInt64
}

// English: Carry refresh intent as an update command instead of relying on
// mutable reload markers inside a snapshot that may be replaced by projection.
// 中文：把刷新意图作为更新命令传递，避免投影替换快照时丢失可变 reload 标记。
struct PTCollectionSnapshotApplyIntent {
    var reloadLogicalRowIDs: Set<PTRowIdentifier> = []
    var reconfigureLogicalRowIDs: Set<PTRowIdentifier> = []
    var reloadPhysicalRowIDs: Set<PTRowIdentifier> = []
    var reconfigurePhysicalRowIDs: Set<PTRowIdentifier> = []
    var reloadSectionIDs: Set<PTSectionIdentifier> = []
}

private struct PTCollectionPhysicalBindingReceipt: Equatable {
    let sectionID: PTSectionIdentifier
    let logicalRowID: PTRowIdentifier
    let rowReceipt: PTCollectionRowReceipt?
}

// UIKit snapshot completions are delivered on the main actor. Keep the
// collection-internal completion contract isolated without changing the
// legacy public PTActionTask alias used by unrelated modules.
typealias PTCollectionMainActorTask = @MainActor () -> Void


//MARK: 界面展示
@objcMembers
@MainActor
public class PTCollectionView: UIView {
    private var boundsChangeTask: Task<Void, Never>?
    
    // 声明一个节流任务
    private var scrollDebounceTask: Task<Void, Never>?
    // English: The native Diffable data source stores stable section and row IDs only.
    // Español: La fuente Diffable nativa solo almacena IDs estables de sección y fila.
    // 中文：原生 Diffable 数据源只保存稳定的 Section/Row ID。
    var diffableDataSource: PTCollectionIDDataSource!

    // English: Expose lightweight refresh diagnostics for the in-app Refresh Lab.
    // Español: Expone diagnósticos ligeros de actualización para el laboratorio integrado.
    // 中文：为内置 Refresh Lab 提供轻量级刷新诊断数据。
    public private(set) var snapshotApplyCount = 0
    // English: Performance counters are opt-in so the default collection path has
    // no per-row logging, visible-cell scan, or payload formatting overhead.
    // 中文：性能计数器默认关闭，正常列表路径不增加逐行日志、可见 Cell 扫描或业务数据格式化开销。
    let performanceDiagnostics = PTCollectionPerformanceDiagnostics()

    public var performanceDiagnosticsEnabled: Bool {
        get { performanceDiagnostics.isEnabled }
        set {
            performanceDiagnostics.setEnabled(newValue)
            updateDiagnostics.setEnabled(newValue)
            cellConfigurationDiagnostics.setEnabled(newValue)
        }
    }

    public var performanceDiagnosticsSnapshot: PTCollectionPerformanceSnapshot {
        performanceDiagnostics.snapshot()
    }

    /// Reopens Smart Prefetch after a page request failed without committing a
    /// new page. Successful pagination naturally reopens the gate when the
    /// collection advances its logical page generation.
    public func resetSmartPrefetchGate() {
        // A token-aware request must be completed by its owner. Keeping this
        // legacy escape hatch for the old callback path preserves source
        // compatibility without letting an unrelated completion close it.
        guard activeSmartPrefetchToken == nil || smartPrefetchRequestIsLegacy else { return }
        resetSmartPrefetchGateInternal()
    }

    func advanceSmartPrefetchGeneration(resetNoMoreData: Bool) {
        smartPrefetchGeneration &+= 1
        if smartPrefetchGeneration == 0 { smartPrefetchGeneration = 1 }
        smartPrefetchDatasetEpoch &+= 1
        if smartPrefetchDatasetEpoch == 0 { smartPrefetchDatasetEpoch = 1 }
        resetSmartPrefetchGateInternal()
        if resetNoMoreData {
            smartPrefetchNoMoreData = false
        }
    }

    @discardableResult
    func admitSmartPrefetchRequest(rowID: PTRowIdentifier,
                                   modelRevision: UInt64,
                                   usesLegacyCallback: Bool) -> PTCollectionLoadMoreToken? {
        guard !smartPrefetchNoMoreData,
              activeSmartPrefetchToken == nil,
              smartPrefetchInFlightGeneration != smartPrefetchGeneration else { return nil }
        let token = PTCollectionLoadMoreToken(generation: smartPrefetchGeneration,
                                              modelRevision: modelRevision,
                                              datasetEpoch: smartPrefetchDatasetEpoch)
        activeSmartPrefetchToken = token
        smartPrefetchRequestIsLegacy = usesLegacyCallback
        smartPrefetchInFlightGeneration = smartPrefetchGeneration
        smartPrefetchInFlightDatasetEpoch = smartPrefetchDatasetEpoch
        lastPrefetchRowID = rowID
        lastPrefetchModelRevision = modelRevision
        return token
    }

    /// Completes the load-more request that owns `token`. Stale completions are
    /// deliberately ignored, including after a structural/model generation
    /// has already advanced.
    @discardableResult
    public func finishSmartPrefetch(_ token: PTCollectionLoadMoreToken,
                                    committed: Bool = false,
                                    noMoreData: Bool = false) -> Bool {
        guard activeSmartPrefetchToken == token,
              token.generation == smartPrefetchGeneration,
              token.datasetEpoch == smartPrefetchDatasetEpoch,
              smartPrefetchInFlightDatasetEpoch == token.datasetEpoch else { return false }
        if noMoreData {
            smartPrefetchNoMoreData = true
        }
        if committed {
            advanceSmartPrefetchGeneration(resetNoMoreData: false)
        } else {
            resetSmartPrefetchGateInternal()
        }
        return true
    }

    private func resetSmartPrefetchGateInternal() {
        smartPrefetchInFlightGeneration = nil
        smartPrefetchInFlightDatasetEpoch = nil
        activeSmartPrefetchToken = nil
        smartPrefetchRequestIsLegacy = false
        lastPrefetchRowID = nil
        lastPrefetchModelRevision = 0
    }

    private func isCurrentSmartPrefetchToken(_ token: PTCollectionLoadMoreToken,
                                             allowingLegacy: Bool = false) -> Bool {
        guard activeSmartPrefetchToken == token,
              token.generation == smartPrefetchGeneration,
              token.datasetEpoch == smartPrefetchDatasetEpoch,
              smartPrefetchInFlightDatasetEpoch == token.datasetEpoch else {
            return false
        }
        return allowingLegacy || !smartPrefetchRequestIsLegacy
    }

    private var activeLegacySmartPrefetchToken: PTCollectionLoadMoreToken? {
        guard smartPrefetchRequestIsLegacy else { return nil }
        return activeSmartPrefetchToken
    }
    // English: Orthogonal layout callbacks capture this revision so an old layout
    // cannot publish a section index after a Diffable replacement.
    // 中文：正交布局回调捕获该修订号，旧 Layout 在 Diffable 替换后不能继续发布过期 Section 下标。
    private var orthogonalSnapshotRevision: UInt64 = 0
    private var orthogonalPageStates: [PTSectionIdentifier: (snapshot: UInt64,
                                                              layout: UInt64,
                                                              page: Int)] = [:]

    public var pendingUpdateCount: Int {
        updateCoordinator.pendingOperationCount
    }

    public var activeUpdateKind: PTCollectionUpdateKind? {
        updateCoordinator.activeOperationKind
    }
    ///Photos
    let photoPrefetchCoordinator = PTCollectionPhotoPrefetchCoordinator()
    var photoAssets: [PHAsset] = []

    lazy var skeletonOverlayView = PTSkeletonOverlayView()
    var activeSkeletonItemCount: Int?
    var activeSkeletonConfiguration: PTCollectionSkeletonConfiguration?
    var skeletonShowTask: Task<Void, Never>?
    var skeletonMinimumVisibleTask: Task<Void, Never>?
    var skeletonMinimumVisibleGeneration: UInt64?
    var skeletonVisibleSince: ContinuousClock.Instant?
    var skeletonIsPending = false
    // English: Preserve the caller's collection alpha while the skeleton owns presentation.
    // Español: Conserva el alpha de la colección mientras el skeleton controla la presentación.
    // 中文：骨架接管展示期间，保留调用方原先设置的 Collection alpha。
    var skeletonUnderlyingCollectionAlpha: CGFloat?
    lazy var presentationCoordinator = PTCollectionPresentationCoordinator()
    var explicitLoadingRequested = false
    var emptyLoadingSkeletonToken: PTCollectionSkeletonRequestToken?
    public internal(set) var isSkeletonVisible = false
    
    ///索引
    lazy var indicator: UIView = {
        let indicatorRadius = viewConfig.indexConfig?.indicatorRadius ?? 0
        let indicator = UIView()
        indicator.frame = CGRect(x: 0, y: 0, width: indicatorRadius * 3, height: indicatorRadius * 2)
        indicator.backgroundColor = viewConfig.indexConfig?.indicatorBackgroundColor ?? .clear
        indicator.alpha = 0
        indicator.addSubview(bigTextLabel)
        
        let maskLayer = CAShapeLayer()
        maskLayer.frame = indicator.frame
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 2.414 * indicatorRadius, y: indicatorRadius))
        path.addLine(to: CGPoint(x: 1.707 * indicatorRadius, y: 1.707 * indicatorRadius))
        path.addArc(withCenter: CGPoint(x: indicatorRadius, y: indicatorRadius), radius: indicatorRadius, startAngle: 0.25 * CGFloat.pi, endAngle: 1.75 * CGFloat.pi, clockwise: true)
        path.close()
        maskLayer.path = path.cgPath
        maskLayer.fillColor = UIColor.red.cgColor
        maskLayer.backgroundColor = UIColor.clear.cgColor
        indicator.layer.mask = maskLayer
        return indicator
    }()
    
    /// CATextLayer的内容默认是上对齐的，不如用label方便
    lazy var bigTextLabel: UILabel = {
        let indicatorRadius = viewConfig.indexConfig?.indicatorRadius ?? 0
        let label = UILabel()
        label.frame = CGRect(x: 0, y: 0, width: indicatorRadius * 2, height: indicatorRadius * 2)
        label.backgroundColor = viewConfig.indexConfig?.indicatorBackgroundColor ?? .clear
        PTUIAccessibility.applyDynamicType(to: label,
                                           font: UIFont.appCustomFont(size: ceil(indicatorRadius * 1.414),
                                                                      customFont: viewConfig.indexConfig?.indexViewHudFont.fontName ?? UIFont.appfont(size: 18).fontName))
        label.textAlignment = .center
        label.layer.cornerRadius = indicatorRadius
        label.layer.masksToBounds = true
        label.textColor = viewConfig.indexConfig?.indicatorTextColor ?? .clear
        return label
    }()
    
    var layerTopSpacing: CGFloat {
        let count = CGFloat(viewConfig.sideIndexTitles?.count ?? 0)
        let floorValue = bounds.height - count * (viewConfig.indexConfig?.itemSize.height ?? 0) - (viewConfig.indexConfig?.itemSpacing ?? 0) * (count - 1)
        return max(0, floor(floorValue) / 2)
    }
    
    var isTouched: Bool = false
    // English: Keep direct references to index labels so scroll updates only
    // repaint the previous and next selection instead of scanning the stack.
    // 中文：保存索引标签引用，滚动时只刷新前后两个选中项，不遍历整个 Stack。
    var indexItemViews: [Int: PTIndexItemView] = [:]
    var lastIndexedSection: Int?
    
    var touchedIndex: Int = 0 {
        didSet {
            if touchedIndex != oldValue {
                PTFeedbackCenter.shared.emit(.selectionChanged)
            }
        }
    }
        
    // 使用 NSKeyValueObservation 替代手动 KVO
    private var lastUpdateTime: CFTimeInterval = 0
    private let scrollThrottleInterval: CFTimeInterval = 0.1 // 10fps
    var lastPrefetchRowID: PTRowIdentifier?
    var lastPrefetchModelRevision: UInt64 = 0
    // Smart prefetch is single-flight for one logical dataset/page generation.
    // Ordinary content mutations (for example a badge update) do not reopen
    // the gate; a committed page or a new query does.
    var smartPrefetchGeneration: UInt64 = 0
    var smartPrefetchDatasetEpoch: UInt64 = 0
    var smartPrefetchInFlightGeneration: UInt64?
    var smartPrefetchInFlightDatasetEpoch: UInt64?
    var smartPrefetchNoMoreData = false
    private var activeSmartPrefetchToken: PTCollectionLoadMoreToken?
    private var smartPrefetchRequestIsLegacy = false
    private var refreshTransactionGeneration: UInt64 = 0
    @nonobjc public private(set) var currentRefreshTransaction: PTCollectionRefreshToken?
    var indexPanGesture: UIPanGestureRecognizer?
    private var lastLayoutBoundsSize: CGSize = .zero
    var indexLayoutSignature: String?
    // English: Invalidate every geometry cache when a runtime layout contract changes.
    // Español: Invalida todas las cachés geométricas cuando cambia el contrato de layout en tiempo de ejecución.
    // 中文：运行时布局契约变化时使全部几何缓存失效。
    var runtimeLayoutRevision: UInt64 = 0
    var isApplyingRuntimeLayoutConfiguration = false
    var isLayoutTransitionActive = false
    
    let layoutCacheCoordinator = PTCollectionLayoutCacheCoordinator()
    var heightCache: PTLRUCache<HeightCacheKey, NSNumber> { layoutCacheCoordinator.height }
    let waterfallCache = PTCollectionWaterfallCacheStore(limit: 50)
    var layoutCache: PTLRUCache<LayoutCacheKey, NSCollectionLayoutSection> { layoutCacheCoordinator.sections }
    // English: Centralize snapshot validation without changing PTCollectionView's public facade.
    // Español: Centraliza la validación del snapshot sin cambiar la fachada pública de PTCollectionView.
    // 中文：集中快照校验，同时不改变 PTCollectionView 的公开门面。
    let dataCoordinator = PTCollectionDataCoordinator()
    // English: Keep the latest mutable models outside the legacy Diffable identifiers.
    // Español: Mantiene los modelos mutables más recientes fuera de los identificadores Diffable heredados.
    // 中文：将最新可变模型保存在旧版 Diffable 标识之外。
    let modelStore = PTCollectionModelStore()
    // English: The receipt describes the last logical commit without retaining
    // mutable business models. It is the comparison source for changed-only updates.
    // 中文：Receipt 只保存上一次逻辑提交的轻量元数据，不持有业务模型，用于 changed-only 比较。
    private(set) var lastCommittedModelReceipt: PTCollectionModelReceipt?
    // English: Keep the previous physical-slot occupants so an infinite
    // projection can compare old and new bindings by slot, not by the new
    // logical occupant alone.
    // 中文：记录上次提交的物理 Slot 占用，按 Slot 比较旧/新绑定，而不是只看新逻辑 Row。
    private var lastCommittedPhysicalBindings: [PTRowIdentifier: PTCollectionPhysicalBindingReceipt] = [:]
    private var lastCommittedSectionIDs: Set<PTSectionIdentifier> = []
    // English: The presentation adapter owns only physical Diffable identities; models stay logical in ModelStore.
    // Español: El adaptador de presentación solo posee identidades físicas Diffable; los modelos siguen siendo lógicos.
    // 中文：展示适配器只管理物理 Diffable 身份，模型始终保留在逻辑 ModelStore 中。
    let presentationAdapter = PTCollectionPresentationAdapter()
    let autoScrollCoordinator = PTCollectionAutoScrollCoordinator()
    let dragCoordinator = PTCollectionDragCoordinator()
    var requestedScrollConfiguration = PTCollectionScrollConfiguration()
    @nonobjc public internal(set) var effectiveScrollStyle = PTCollectionScrollStyle.normal
    @nonobjc public internal(set) var lastScrollError: PTCollectionScrollError?
    @nonobjc public internal(set) var currentPageContext: PTCollectionPageContext?
    var didSetInitialPage = false
    // English: Record whether content refresh reaches the Provider and Configure stages.
    // Español: Registra si el refresco de contenido alcanza las etapas Provider y Configure.
    // 中文：记录内容刷新是否真正进入 Provider 和 Configure 阶段。
    let cellConfigurationDiagnostics = PTCollectionCellConfigurationDiagnostics()
    // English: Track only the latest binding metadata per cell identity; no
    // business model or cell is retained by this ledger.
    // 中文：每个 Cell 只记录最新绑定元数据，不持有业务模型或 Cell 实例。
    private var cellBindingReceipts: [ObjectIdentifier: PTCollectionCellBindingReceipt] = [:]
    private var cellBindingGeneration: UInt64 = 0
    // English: Queue update operations instead of dropping overlapping snapshots.
    // Español: Encola operaciones de actualización en lugar de descartar snapshots solapados.
    // 中文：排队处理更新操作，不再丢弃重叠快照。
    private lazy var updateDiagnostics = PTCollectionUpdateDiagnostics { [weak self] in
        guard let self, let dataSource = self.diffableDataSource else {
            return (sections: 0, items: 0)
        }
        let snapshot = dataSource.snapshot()
        return (sections: snapshot.numberOfSections, items: snapshot.numberOfItems)
    }
    lazy var updateCoordinator = PTCollectionUpdateCoordinator(diagnostics: updateDiagnostics)
    let scrollObserverMultiplexer = PTCollectionScrollObserverMultiplexer()
    
    private var fallbackLayouts: [Int: NSCollectionLayoutSection] = [:]
    private var didReportFallbackLayout = false
    private var didReportWaterfallFallbackLayout = false
    private var memoryWarningRegistration: UUID?
    // The PhotoKit prefetch extension reads the active attachment generation
    // from another source file; keep mutation local to PTCollectionView while
    // exposing the getter to its internal collaborators.
    private(set) var runtimeAttachmentGeneration: UInt64 = 0
    let refreshCoordinator = PTCollectionRefreshCoordinator()
    
    lazy var collectionView : PTBaseCollectionView = {
        var view = PTBaseCollectionView(frame: .zero, collectionViewLayout: self.comboLayout())
        view.backgroundColor = .clear
        view.delegate = self
        view.isUserInteractionEnabled = true
        view.isPrefetchingEnabled = true
        // 1. 在初始化 collectionView 时启用 Drag & Drop
        view.dragInteractionEnabled = self.viewConfig.canMoveItem
        view.dragDelegate = self
        view.dropDelegate = self
        if #available(iOS 26.0, *) {
            view.topEdgeEffect.isHidden = self.viewConfig.topEdgeEffectIsHidden
            view.bottomEdgeEffect.isHidden = self.viewConfig.bottomEdgeEffectIsHidden
        }
        view.contentOffSetZero = self.viewConfig.contentOffSetZero
        if self.viewConfig.scrollConfiguration.style != .normal {
            view.alwaysBounceHorizontal = self.viewConfig.scrollConfiguration.style.isHorizontal
            view.alwaysBounceVertical = !self.viewConfig.scrollConfiguration.style.isHorizontal
        } else {
            switch self.viewConfig.viewType {
            case .Normal,.Gird,.WaterFall,.Tag:
                view.alwaysBounceHorizontal = false
                view.alwaysBounceVertical = true
            case .Custom:
                view.alwaysBounceHorizontal = self.viewConfig.alwaysBounceHorizontal
                view.alwaysBounceVertical = self.viewConfig.alwaysBounceVertical
            case .HorizontalLayoutSystem,.Horizontal:
                view.alwaysBounceHorizontal = true
                view.alwaysBounceVertical = false
            }
        }
        view.showsVerticalScrollIndicator = self.viewConfig.showsVerticalScrollIndicator
        view.showsHorizontalScrollIndicator = self.viewConfig.showsHorizontalScrollIndicator
        view.contentInsetAdjustmentBehavior = self.viewConfig.contentInsetAdjustmentBehavior
        
        refreshCoordinator.configure(view,
                                     config: self.viewConfig,
                                     onHeader: { [weak self] in
            PTGCDManager.shared.runOnMain {
                self?.adoptRefreshTransactionFromControls()
                self?.headerRefreshTask?()
            }
                                     },
                                     onFooter: { [weak self] in
            PTGCDManager.shared.runOnMain {
                self?.adoptRefreshTransactionFromControls()
                self?.footRefreshTask?()
            }
                                     })

        view.registerSupplementaryView(classs: [NSStringFromClass(PTBaseCollectionReusableView.self):PTBaseCollectionReusableView.self], kind: UICollectionView.elementKindSectionHeader)
        view.registerSupplementaryView(classs: [NSStringFromClass(PTBaseCollectionReusableView.self):PTBaseCollectionReusableView.self], kind: UICollectionView.elementKindSectionFooter)
        if self.viewConfig.viewForPhoto {
            view.prefetchDataSource = self
        }
        return view
    }()
    
    lazy var indexContainerView: UIView = {
        let view = UIView()
        view.backgroundColor = viewConfig.indexConfig?.indexViewBackgroundColor
        return view
    }()
    
    let topSpacer = UIView()
    let bottomSpacer = UIView()

    lazy var stackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.distribution = .equalSpacing
        stack.spacing = viewConfig.indexConfig?.itemSpacing ?? 0
        return stack
    }()
    
    //MARK: Cell datasource handler
    open var headerInCollection: PTReusableViewHandler?
    open var footerInCollection: PTReusableViewHandler?
    open var cellInCollection: PTCellInCollectionHandler?
    open var cellInCollectionV2: PTCellInCollectionV2Handler?
    open var configureCell: PTCellConfigurationHandler?
    
    //MARK: Cell delegate handler
    open var collectionDidSelect: PTCellDidSelectedHandler?
    open var collectionWillDisplay: PTCellDisplayHandler?
    open var collectionDidEndDisplay: PTCellDisplayHandler?
    
    //MARK: UIScrollView call back
    open var collectionWillBeginDecelerating: PTCollectionViewScrollHandler?
    open var collectionViewDidScroll: PTCollectionViewScrollHandler?
    open var collectionWillBeginDragging: PTCollectionViewScrollHandler?
    open var collectionDidEndDragging: ((UICollectionView,Bool) -> Void)?
    open var collectionDidEndDecelerating: PTCollectionViewScrollHandler?
    open var collectionDidEndScrollingAnimation: PTCollectionViewScrollHandler?
    open var collectionDidScrolltoTop: PTCollectionViewScrollHandler?
    open var collectionWillEndDraging: ((_ scrollView: UIScrollView, _ velocity: CGPoint, _ targetContentOffset: UnsafeMutablePointer<CGPoint>) -> Void)?

    // English: Typed page callbacks are Swift-only to preserve the Objective-C facade.
    // Español: Los callbacks tipados de página son solo Swift para conservar la fachada Objective-C.
    // 中文：类型化页面回调仅提供 Swift 入口，保证 Objective-C 门面兼容。
    @nonobjc public var onPageChanged: (@MainActor (PTCollectionPageContext) -> Void)?
    @nonobjc public var onPageScrollCompleted: (@MainActor (PTCollectionPageContext) -> Void)?
    // English: Use this callback when callers need logical identity during infinite presentation.
    // Español: Usa este callback cuando el consumidor necesite identidad lógica durante la presentación infinita.
    // 中文：无限循环展示时，业务应使用这个回调获取稳定的逻辑身份。
    @nonobjc public var onLogicalItemSelected: (@MainActor (PTCollectionLogicalSelectionContext) -> Void)?
    @nonobjc public var onDragLifecycle: (@MainActor (PTCollectionDragContext) -> Void)?
    @nonobjc public var canBeginDrag: (@MainActor (PTCollectionCellContext) -> Bool)?
    @nonobjc public var canDropItem: (@MainActor (PTCollectionDragContext) -> Bool)?
    @nonobjc public var onDragCommit: (@MainActor (PTCollectionDragContext) -> Void)?

    @nonobjc public internal(set) var currentPage: Int = 0
    @nonobjc public internal(set) var totalPages: Int = 0

    // English: Internal controller observers keep PTCollectionView's delegate ownership intact.
    // Español: Los observadores internos conservan la propiedad del delegate de PTCollectionView.
    // 中文：内部控制器观察通道保留 PTCollectionView 对 delegate 的所有权。
    var listControllerDidScroll: PTCollectionViewScrollHandler?
    var listControllerDidEndDragging: (@MainActor (UICollectionView, Bool) -> Void)?
    
    //MARK: Orthogonal Scroll handler (正交滚动专用)
    /// 正交滚动 (横向滑动) 的实时偏移量回调: (SectionIndex, CGPoint)
    open var orthogonalDidScroll:  ((Int, CGPoint) -> Void)?
    /// 正交滚动 (横向滑动) 翻页改变时的回调: (SectionIndex, 当前页码 CurrentPage)
    open var orthogonalPageDidChange: ((Int, Int) -> Void)?
    
    // 🌟 新增：无感知触底预加载回调
    /// 无感知触底预加载事件触发回调
    /// ⚠️ 注意：外部收到此回调后，务必自行进行 isLoading 状态拦截，防止重复触发请求
    open var collectionWillReachBottomTask: PTActionTask?
    /// Token-aware load-more callback. The owner must call
    /// `finishSmartPrefetch(_:)` with the received token.
    @nonobjc open var collectionWillReachBottomTokenTask: (@MainActor (PTCollectionLoadMoreToken) -> Void)?
    
    ///头部刷新事件
    open var headerRefreshTask: PTActionTask?
    ///底部刷新事件
    open var footRefreshTask: PTActionTask?
    
    //MARK: Cell layout (仅仅限于在瀑布流或者自定义的情况下使用)
    // A height calculator is an executable geometry contract. Replacing it
    // invalidates both the measured row heights and the waterfall prefix
    // checkpoints; callers do not have to remember a second invalidation API.
    open var waterFallLayout: ((Int, AnyObject) -> CGFloat)? {
        didSet {
            runtimeLayoutRevision &+= 1
            clearLayoutCaches()
        }
    }
    /// Stable caller-owned version of the waterfall measurement contract.
    /// Zero means that the closure has no reusable proof and geometry must be
    /// measured again instead of trusting a cached height.
    @nonobjc open var waterfallMeasurementVersion: UInt64 = 0 {
        didSet {
            guard oldValue != waterfallMeasurementVersion else { return }
            runtimeLayoutRevision &+= 1
            clearLayoutCaches()
        }
    }
    open var customerLayout: ((Int,PTSection) -> NSCollectionLayoutGroup)?
    // English: Prefer this callback when a custom group depends on the current container size.
    // Español: Prefiere este callback cuando un grupo personalizado depende del tamaño actual del contenedor.
    // 中文：当自定义分组依赖当前容器尺寸时，优先使用这个回调。
    open var customerLayoutWithEnvironment: ((Int, PTSection, NSCollectionLayoutEnvironment) -> NSCollectionLayoutGroup)?
    open var customerReuseViews: ((Int,PTSection) -> [NSCollectionLayoutBoundarySupplementaryItem])?

    ///当空数据View展示的时候,点击回调
    open var emptyTap: ((UIView?) -> Void)?
    open var emptyButtonTap: ((UIView?) -> Void)?

    ///CollectionView的DecorationItem囘調(自定義模式下使用)
    open var decorationInCollectionView: PTDecorationInCollectionHandler?
    
    ///CollectionView的DecorationItem重新設置囘調(自定義模式下使用)
    open var decorationViewReset: PTViewInDecorationResetHandler?
    
    ///CollectionView的DecorationItem内的Item与Header&Footer重新設置囘調(自定義模式下使用)
    open var decorationCustomLayoutInsetReset: ((Int,PTSection) -> NSDirectionalEdgeInsets)?
    
    public var contentCollectionView:UICollectionView { collectionView }
    public var collectionSectionDatas:[PTSection] {
        modelStore.resolvedSections(diffableDataSource.snapshot().sectionIdentifiers)
    }
    
    //MARK: Swipe handler
    open var indexPathSwipe: PTCollectionViewCanSwipeHandler?
    open var swipeLeftHandler :PTCollectionViewSwipeHandler?
    open var swipeRightHandler: PTCollectionViewSwipeHandler?
    
    open var itemMoveTo: ((_ cView:UICollectionView,_ move:IndexPath,_ to:IndexPath) -> Void)?
    
    open var forceController: ((_ collectionView:UICollectionView,_ indexPath:IndexPath,_ sectionModel:PTSection) -> UIViewController?)?
    open var forceActions: ((_ collectionView:UICollectionView,_ indexPath:IndexPath,_ sectionModel:PTSection) -> [UIAction]?)?
    /// 数据输入无法用于创建合法快照时的错误回调。
    open var collectionUpdateError: PTCollectionViewUpdateErrorHandler?

    public var viewConfig: PTCollectionViewConfig! {
        didSet {
            guard let config = viewConfig else { return }
            guard oldValue != nil, !isApplyingRuntimeLayoutConfiguration else { return }
            // English: Route legacy config replacement through the same serialized layout transaction.
            // Español: Dirige el reemplazo heredado de configuración por la misma transacción serializada.
            // 中文：旧版配置替换也必须进入同一个串行布局事务。
            enqueueRuntimeLayoutTransition(candidate: config.pt_runtimeCopy(),
                                            sourceType: oldValue?.viewType ?? config.viewType,
                                            animated: false,
                                            scrollPolicy: .firstVisibleItem,
                                            completion: nil)
        }
    }
    
    // Registration is keyed by reuse ID plus the effective class/nib
    // signature. A host can legitimately swap either during a structure
    // transaction; treating the ID alone as registered leaves stale reuse
    // behavior in the collection view.
    var registeredCells: [String: String] = [:]
    var registeredSupplementary: [String: String] = [:]
    
    //MARK: 界面展示
    public init(viewConfig: PTCollectionViewConfig!) {
        super.init(frame: .zero)
        self.viewConfig = viewConfig ?? PTCollectionViewConfig()
        setupCollectionView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.viewConfig = PTCollectionViewConfig()
        setupCollectionView()
    }

    private func setupCollectionView() {
        isUserInteractionEnabled = true
        self.registerClassCells(classs: ["CELL":UICollectionViewCell.self])

        addSubview(collectionView)
        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        if viewConfig.canMoveItem {
            collectionView.allowsMoveItem()
        }
        setIndexViews()

        scrollObserverMultiplexer.add { [weak self] collectionView in
            guard let self, !self.isLayoutTransitionActive else { return }
            self.listControllerDidScroll?(collectionView)
            self.collectionViewDidScroll?(collectionView)
        }
        
        setupDiffableDataSource()
        setiOS17EmptyDataView()
        requestedScrollConfiguration = viewConfig.scrollConfiguration
        _ = applyScrollConfiguration(viewConfig.scrollConfiguration, rebuildLayout: false)

        skeletonOverlayView.isHidden = true
        addSubview(skeletonOverlayView)
        skeletonOverlayView.snp.makeConstraints { make in
            make.edges.equalTo(collectionView)
        }
    }

    // English: Stop PhotoKit prefetching when the list leaves the active view hierarchy.
    // Español: Detiene la precarga de PhotoKit cuando la lista abandona la jerarquía de vistas activa.
    // 中文：列表离开当前视图层级时停止 PhotoKit 预取。
    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            tearDownRuntimeResources()
        } else {
            runtimeAttachmentGeneration &+= 1
            if runtimeAttachmentGeneration == 0 { runtimeAttachmentGeneration = 1 }
            autoScrollCoordinator.setVisible(true)
            // English: Use one Core-level memory warning fan-out while the list is attached.
            // Español: Usa una distribución de advertencias de memoria mientras la lista está adjunta.
            // 中文：列表附着到窗口后才注册统一的内存警告分发。
            registerMemoryWarningHandlerIfNeeded()
        }
    }

    // English: UIKit calls this before the view can be released, so all actor-isolated
    // cleanup stays in the MainActor lifecycle instead of deinit.
    // Español: UIKit llama a esto antes de liberar la vista; la limpieza aislada por actor
    // permanece en el ciclo de vida de MainActor en lugar de deinit.
    // 中文：UIKit 会在释放视图前调用这里，因此所有 actor-isolated 清理都留在 MainActor
    // 生命周期中，不再放到 deinit。
    private func tearDownRuntimeResources() {
        runtimeAttachmentGeneration &+= 1
        if runtimeAttachmentGeneration == 0 { runtimeAttachmentGeneration = 1 }
        boundsChangeTask?.cancel()
        scrollDebounceTask?.cancel()
        if presentationCoordinator.skeletonRequested || skeletonIsPending || isSkeletonVisible {
            abortSkeletonSessionForLifecycle()
        }
        updateCoordinator.cancelPending()
        autoScrollCoordinator.setVisible(false)
        photoPrefetchCoordinator.teardown()
        cellBindingReceipts.removeAll(keepingCapacity: true)
        resetSmartPrefetchGateInternal()
        smartPrefetchNoMoreData = false
        currentRefreshTransaction = nil
        unregisterMemoryWarningHandler()
    }

    // English: Register only while the collection is alive in the active view hierarchy.
    // Español: Registra solo mientras la colección permanece viva en la jerarquía de vistas activa.
    // 中文：仅在列表处于活动视图层级时注册内存警告回调。
    private func registerMemoryWarningHandlerIfNeeded() {
        guard memoryWarningRegistration == nil else { return }
        let generation = runtimeAttachmentGeneration
        memoryWarningRegistration = PTMemoryWarningCoordinator.shared.register { [weak self, generation] in
            guard let self, self.runtimeAttachmentGeneration == generation else { return }
            self.didReceiveMemoryWarning()
        }
    }

    // English: Teardown stays on MainActor; deinit must not touch actor-isolated properties.
    // Español: La limpieza permanece en MainActor; deinit no toca propiedades aisladas por actor.
    // 中文：清理动作留在 MainActor 上，deinit 不再访问 actor-isolated 属性。
    private func unregisterMemoryWarningHandler() {
        guard let registration = memoryWarningRegistration else { return }
        memoryWarningRegistration = nil
        PTMemoryWarningCoordinator.shared.unregister(registration)
    }
    
    private func didReceiveMemoryWarning() {
        layoutCache.removeAll()
        heightCache.removeAll()
        waterfallCache.removeAll()
        fallbackLayouts.removeAll()
        photoPrefetchCoordinator.removeAll()
        cellBindingReceipts.removeAll(keepingCapacity: true)
    }
    
    ///展示界面
    public override func layoutIfNeeded() {
        super.layoutIfNeeded()
    }
    
    public override func layoutSubviews() {
        super.layoutSubviews()
        let layoutSize = collectionView.bounds.size
        if layoutSize != .zero, layoutSize != lastLayoutBoundsSize {
            lastLayoutBoundsSize = layoutSize
            runtimeLayoutRevision &+= 1
            clearLayoutCaches()
            // English: Rebuild custom groups only when the real container size changes.
            // Español: Reconstruye los grupos personalizados solo cuando cambia el tamaño real del contenedor.
            // 中文：仅在真实容器尺寸变化时重新生成自定义布局分组。
            collectionView.collectionViewLayout.invalidateLayout()
        }
        updateIndexPlacementIfNeeded()
        updateSkeletonLayout()
        updatePageGeometry(reason: .geometryChanged)
    }


}

extension PTCollectionView {
    func reportUpdateError(_ error: PTCollectionViewUpdateError) {
        collectionUpdateError?(error)
    }

    func validateSections(_ sections: [PTSection], against snapshot: PTCollectionIDSnapshot? = nil) -> Bool {
        let error: PTCollectionViewUpdateError?
        if let snapshot {
            error = dataCoordinator.validationError(for: sections, against: snapshot)
        } else {
            error = dataCoordinator.validationError(for: sections)
        }
        if let error {
            reportUpdateError(error)
            return false
        }
        return true
    }

    func validateRows(_ rows: [PTRows], against snapshot: PTCollectionIDSnapshot) -> Bool {
        if let error = dataCoordinator.validationError(for: rows, against: snapshot) {
            reportUpdateError(error)
            return false
        }
        return true
    }

    // English: Resolve models by stable identity so content callbacks never depend on stale snapshot objects.
    // Español: Resuelve los modelos por identidad estable para que los callbacks no dependan de objetos obsoletos del snapshot.
    // 中文：通过稳定身份解析模型，避免内容回调依赖旧快照对象。
    func resolvedSection(_ section: PTSection) -> PTSection {
        modelStore.resolvedSection(section)
    }

    func resolvedSection(_ identifier: PTSectionIdentifier) -> PTSection {
        modelStore.resolvedSection(identifier) ?? PTSection(identifier: identifier.rawValue)
    }

    func resolvedRow(_ row: PTRows) -> PTRows {
        modelStore.resolvedRow(row)
    }

    func resolvedRow(_ identifier: PTRowIdentifier) -> PTRows {
        let logicalIdentifier = presentationAdapter.logicalID(for: identifier)
        return modelStore.resolvedRow(logicalIdentifier) ?? PTRows(diffId: logicalIdentifier.rawValue)
    }

    // English: Replace the compatibility store after a structural mutation.
    // Español: Reemplaza el almacén compatible después de una mutación estructural.
    // 中文：结构发生变化后同步兼容模型仓库。
    func synchronizeModelStore(with snapshot: PTCollectionIDSnapshot) {
        guard !presentationAdapter.isActive else {
            // English: Infinite physical IDs are a projection, never a logical model update.
            // Español: Los IDs físicos infinitos son una proyección, nunca una actualización del modelo lógico.
            // 中文：无限循环的物理 ID 只是投影，不能反向写入逻辑模型仓库。
            return
        }
        modelStore.synchronize(with: snapshot)
    }


}

extension PTCollectionView {
    // English: Apply a snapshot only from the MainActor update coordinator.
    // Español: Aplica un snapshot solo desde el coordinador de actualizaciones de MainActor.
    // 中文：只允许 MainActor 更新协调器提交快照。
    func applySnapshot(_ snapshot: PTCollectionIDSnapshot,
                       animatingDifferences: Bool,
                       invalidatesOrthogonalGeometry: Bool = true,
                       intent: PTCollectionSnapshotApplyIntent = .init(),
                       completion: PTCollectionMainActorTask? = nil) {
        // Always rebuild an identity-only snapshot. The caller's temporary
        // reload markers are not a durable command and are especially easy to
        // lose when an infinite presentation replaces the logical snapshot
        // with its bounded physical projection.
        let sourceSnapshot = presentationAdapter.isActive
            ? presentationSnapshotFromModelStore()
            : snapshot
        var snapshotToApply = identitySnapshot(from: sourceSnapshot)
        // Both the old-slot comparison and the pending physical receipt must
        // resolve against the same current logical model. The previous code
        // used `lastCommittedModelReceipt` for the first pass, which could
        // misclassify an already-mutated reuse ID as an unchanged cell.
        let currentReceipt = modelStore.makeReceipt()
        let currentBindings = physicalBindings(for: snapshotToApply,
                                               receipt: currentReceipt)
        let currentPhysicalIDs = Set(snapshotToApply.itemIdentifiers)

        var reloadIDs = Set(intent.reloadPhysicalRowIDs)
        reloadIDs.formUnion(physicalIDs(for: intent.reloadLogicalRowIDs,
                                        in: currentPhysicalIDs))
        var reconfigureIDs = Set(intent.reconfigurePhysicalRowIDs)
        reconfigureIDs.formUnion(physicalIDs(for: intent.reconfigureLogicalRowIDs,
                                             in: currentPhysicalIDs))

        // Only compare a physical slot when it existed in the previously
        // committed projection. New physical items are intentionally left
        // unmarked so UIKit performs its normal initial configuration.
        for physicalID in currentPhysicalIDs {
            guard let previous = lastCommittedPhysicalBindings[physicalID],
                  let current = currentBindings[physicalID] else { continue }
            if previous.logicalRowID != current.logicalRowID {
                reloadIDs.insert(physicalID)
                reconfigureIDs.remove(physicalID)
                continue
            }
            guard let previousRow = previous.rowReceipt,
                  let currentRow = current.rowReceipt else { continue }
            let currentClassSignature = currentRow.cellClassSignature
            if previousRow.reuseID != currentRow.reuseID
                || previousRow.cellClassSignature != currentClassSignature
                || previousRow.nibName != currentRow.nibName {
                reloadIDs.insert(physicalID)
                reconfigureIDs.remove(physicalID)
            }
        }
        reconfigureIDs.subtract(reloadIDs)

        let commonSections = lastCommittedSectionIDs.intersection(Set(snapshotToApply.sectionIdentifiers))
        let reloadSections = intent.reloadSectionIDs.intersection(commonSections)
        if !reloadSections.isEmpty {
            snapshotToApply.reloadSections(Array(reloadSections))
        }
        let validReloadIDs = reloadIDs.intersection(currentPhysicalIDs)
        let validReconfigureIDs = reconfigureIDs.intersection(currentPhysicalIDs)
        if !validReloadIDs.isEmpty {
            snapshotToApply.reloadItemIdentifiers(Array(validReloadIDs))
        }
        if !validReconfigureIDs.isEmpty {
            snapshotToApply.reconfigureItemIdentifiers(Array(validReconfigureIDs))
        }

        snapshotApplyCount += 1
        let pendingReceipt = currentReceipt
        let pendingPhysicalBindings = physicalBindings(for: snapshotToApply,
                                                       receipt: pendingReceipt)
        let pendingSectionIDs = Set(snapshotToApply.sectionIdentifiers)
        let applyToken = performanceDiagnostics.begin(.snapshotApply)
        let skeletonRequestToken = skeletonRequestTokenForSnapshotApply()
        if invalidatesOrthogonalGeometry {
            orthogonalSnapshotRevision &+= 1
        }
        let validSectionIDs = Set(snapshotToApply.sectionIdentifiers)
        orthogonalPageStates = orthogonalPageStates.filter { validSectionIDs.contains($0.key) }
        diffableDataSource.apply(
            snapshotToApply,
            animatingDifferences: animatingDifferences
        ) { [weak self] in
            self?.performanceDiagnostics.end(applyToken)
            self?.setiOS17EmptyDataView()
            if let self {
                // The receipt represents a committed Diffable state, not the
                // model state merely prepared before UIKit accepted the apply.
                self.lastCommittedModelReceipt = pendingReceipt
                self.lastCommittedPhysicalBindings = pendingPhysicalBindings
                self.lastCommittedSectionIDs = pendingSectionIDs
                // A real non-empty Diffable commit is the authoritative
                // skeleton completion event. The token is captured when this
                // apply is admitted so a newer skeleton cannot be dismissed
                // by an older completion.
                _ = self.commitSkeletonForSnapshotApply(
                    requestToken: skeletonRequestToken,
                    itemCount: self.diffableDataSource.snapshot().numberOfItems
                )
                self.cellConfigurationDiagnostics.finish(operationID: self.updateCoordinator.activeOperationID,
                                                         kind: self.updateCoordinator.activeOperationKind ?? .structure)
                self.applyInitialPageIfNeeded()
            }
            completion?()
        }
    }

    private func identitySnapshot(from snapshot: PTCollectionIDSnapshot) -> PTCollectionIDSnapshot {
        var result = PTCollectionIDSnapshot()
        result.appendSections(snapshot.sectionIdentifiers)
        for sectionID in snapshot.sectionIdentifiers {
            let itemIDs = snapshot.itemIdentifiers(inSection: sectionID)
            if !itemIDs.isEmpty {
                result.appendItems(itemIDs, toSection: sectionID)
            }
        }
        return result
    }

    private func physicalBindings(for snapshot: PTCollectionIDSnapshot,
                                 receipt: PTCollectionModelReceipt? = nil)
        -> [PTRowIdentifier: PTCollectionPhysicalBindingReceipt] {
        var result: [PTRowIdentifier: PTCollectionPhysicalBindingReceipt] = [:]
        result.reserveCapacity(snapshot.numberOfItems)
        for sectionID in snapshot.sectionIdentifiers {
            for physicalID in snapshot.itemIdentifiers(inSection: sectionID) {
                let logicalID = logicalRowIdentifier(for: physicalID)
                result[physicalID] = PTCollectionPhysicalBindingReceipt(
                    sectionID: sectionID,
                    logicalRowID: logicalID,
                    rowReceipt: (receipt ?? lastCommittedModelReceipt)?.rowMetadata[logicalID]
                        ?? modelStore.rowReceipt(for: logicalID)
                )
            }
        }
        return result
    }

    private func physicalIDs(for logicalIDs: Set<PTRowIdentifier>,
                             in currentPhysicalIDs: Set<PTRowIdentifier>) -> Set<PTRowIdentifier> {
        var result = Set<PTRowIdentifier>()
        for logicalID in logicalIDs {
            let candidates = presentationAdapter.isActive
                ? presentationAdapter.physicalIDs(for: logicalID)
                : [logicalID]
            result.formUnion(candidates.filter(currentPhysicalIDs.contains))
        }
        return result
    }

    // English: Keep structural and content animations independently configurable.
    // Español: Mantiene configurables por separado las animaciones estructurales y de contenido.
    // 中文：让结构更新和内容刷新分别控制动画。
    private var structureAnimationEnabled: Bool {
        viewConfig.structureUpdateAnimationEnabled && !viewConfig.refreshWithoutAnimation
    }

    private var contentAnimationEnabled: Bool {
        viewConfig.contentUpdateAnimationEnabled && !viewConfig.refreshWithoutAnimation
    }

    // English: Resolve requested index paths to stable IDs without reading mutable model objects from Diffable.
    // Español: Resuelve los index paths solicitados a IDs estables sin leer modelos mutables desde Diffable.
    // 中文：将请求的 IndexPath 解析成稳定 ID，不从 Diffable 读取可变模型对象。
    private func rowIdentifiers(for indexPaths: Set<IndexPath>,
                                in snapshot: PTCollectionIDSnapshot) -> [PTRowIdentifier] {
        var result: [PTRowIdentifier] = []
        var seen = Set<PTRowIdentifier>()
        for indexPath in indexPaths {
            guard snapshot.sectionIdentifiers.indices.contains(indexPath.section) else { continue }
            let section = snapshot.sectionIdentifiers[indexPath.section]
            let rows = snapshot.itemIdentifiers(inSection: section)
            guard rows.indices.contains(indexPath.item) else { continue }
            let row = rows[indexPath.item]
            if seen.insert(row).inserted {
                result.append(row)
            }
        }
        return result
    }

    private func logicalRowIdentifiers(for indexPaths: Set<IndexPath>,
                                      in snapshot: PTCollectionIDSnapshot) -> [PTRowIdentifier] {
        rowIdentifiers(for: indexPaths, in: snapshot).map { logicalRowIdentifier(for: $0) }
    }

    private func rowIdentifiers(for sectionIndexes: Set<Int>,
                                in snapshot: PTCollectionIDSnapshot) -> [PTRowIdentifier] {
        var result: [PTRowIdentifier] = []
        var seen = Set<PTRowIdentifier>()
        for index in sectionIndexes {
            guard snapshot.sectionIdentifiers.indices.contains(index) else { continue }
            let section = snapshot.sectionIdentifiers[index]
            for row in snapshot.itemIdentifiers(inSection: section) where seen.insert(row).inserted {
                result.append(row)
            }
        }
        return result
    }

    // English: Update visible cells in place and let Diffable handle only cells without a direct fast path.
    // Español: Actualiza las celdas visibles en sitio y deja que Diffable procese las restantes.
    // 中文：原地更新可见 Cell，其余 Cell 才交给 Diffable 处理。
    @discardableResult
    private func reconfigureVisibleCells(for rowIdentifiers: [PTRowIdentifier]) -> Set<PTRowIdentifier> {
        var configured = Set<PTRowIdentifier>()
        for rowIdentifier in rowIdentifiers {
            guard let indexPath = diffableDataSource.indexPath(for: rowIdentifier),
                  let cell = collectionView.cellForItem(at: indexPath),
                  snapshotSection(at: indexPath.section) != nil else {
                continue
            }

            let section = resolvedSection(diffableDataSource.snapshot().sectionIdentifiers[indexPath.section])
            let row = resolvedRow(rowIdentifier)
            let context = PTCollectionCellContext(section: section,
                                                   row: row,
                                                   indexPath: indexPath,
                                                   logicalIndexPath: logicalIndexPath(for: indexPath),
                                                   logicalRowID: logicalRowIdentifier(for: rowIdentifier),
                                                   isInfiniteProjection: presentationAdapter.isActive)
            cellConfigurationDiagnostics.fingerprint(operationID: updateCoordinator.activeOperationID,
                                                     row: row,
                                                     indexPath: indexPath,
                                                     phase: "visible-read")
            var didConfigure = false

            if let normalCell = cell as? PTBaseNormalCell {
                didConfigure = normalCell.reconfigureContent(with: context)
            }
            if !didConfigure,
               let fusionCell = cell as? PTFusionCellProtocol,
               let fusionModel = row.dataModel as? PTFusionCellModel {
                fusionCell.cellModel = fusionModel
                didConfigure = true
            }
            if !didConfigure,
               let bindableCell = cell as? PTAnyCellBindable,
               let dataModel = row.dataModel {
                bindableCell.pt_bindAny(dataModel)
                didConfigure = true
            }
            // Keep visible reconfiguration semantically identical to the
            // provider path: swipe state and the public configure callback are
            // applied even when a specialized binding fast path handled data.
            configureSwipeCell(cell,
                               collectionView: collectionView,
                               sectionModel: section,
                               indexPath: indexPath)
            if let configureCell {
                configureCell(collectionView, cell, context)
                didConfigure = true
            }

            if didConfigure {
                configured.insert(rowIdentifier)
                recordCellBinding(cell,
                                  rowID: logicalRowIdentifier(for: rowIdentifier),
                                  row: row,
                                  physicalRowID: rowIdentifier,
                                  sectionID: snapshotSection(at: indexPath.section))
                cellConfigurationDiagnostics.configure(operationID: updateCoordinator.activeOperationID,
                                                        rowID: rowIdentifier,
                                                        indexPath: indexPath,
                                                        cell: cell,
                                                        visible: true)
            }
        }
        return configured
    }

    func recordCellBinding(_ cell: UICollectionViewCell,
                           rowID: PTRowIdentifier,
                           row: PTRows,
                           physicalRowID: PTRowIdentifier? = nil,
                           sectionID: PTSectionIdentifier? = nil) {
        cellBindingGeneration &+= 1
        if cellBindingGeneration == 0 { cellBindingGeneration = 1 }
        let classSignature = PTCollectionModelReceipt.cellClassSignature(for: row)
        cellBindingReceipts[ObjectIdentifier(cell)] = PTCollectionCellBindingReceipt(
            sectionID: sectionID,
            physicalRowID: physicalRowID ?? rowID,
            logicalRowID: rowID,
            contentRevision: modelStore.contentRevision(for: rowID),
            reuseID: row.reuseID,
            reuseSignature: "\(row.reuseID)|\(classSignature)|\(row.nibName)",
            generation: cellBindingGeneration
        )
    }

    func releaseCellBinding(_ cell: UICollectionViewCell) {
        cellBindingReceipts.removeValue(forKey: ObjectIdentifier(cell))
    }

    // UIKit may deliver didEndDisplaying for an old index path after a reused
    // cell has already been rebound. Consume a receipt only when the current
    // physical/logical occupant still belongs to that receipt; otherwise the
    // stale callback must fail closed and leave the newer binding intact.
    func hasCurrentCellBinding(_ cell: UICollectionViewCell, at indexPath: IndexPath) -> Bool {
        guard let receipt = cellBindingReceipts[ObjectIdentifier(cell)] else { return true }
        let snapshot = diffableDataSource.snapshot()
        guard let currentPhysicalID = diffableDataSource.itemIdentifier(for: indexPath) else {
            return !snapshot.itemIdentifiers.contains(receipt.physicalRowID)
        }
        return currentPhysicalID == receipt.physicalRowID
            && logicalRowIdentifier(for: currentPhysicalID) == receipt.logicalRowID
    }

    func releaseCellBinding(_ cell: UICollectionViewCell, at indexPath: IndexPath) {
        // A reused cell can receive an old didEndDisplaying callback after it
        // has already become the current occupant again. Never erase that
        // newer receipt while UIKit still reports the same cell at the path.
        if collectionView.cellForItem(at: indexPath) === cell {
            return
        }
        guard hasCurrentCellBinding(cell, at: indexPath) else { return }
        releaseCellBinding(cell)
    }

    private func commitContentReceipt(rowIDs: Set<PTRowIdentifier>,
                                      sectionIDs: Set<PTSectionIdentifier>) {
        guard let previous = lastCommittedModelReceipt,
              previous.sectionIdentifiers == modelStore.sectionIdentifiers() else {
            lastCommittedModelReceipt = modelStore.makeReceipt()
            refreshCommittedPhysicalBindings()
            return
        }
        var logicalRowIDs = rowIDs
        for sectionID in sectionIDs {
            logicalRowIDs.formUnion(modelStore.rowIdentifiers(in: sectionID))
        }
        var rowMetadata = previous.rowMetadata
        for rowID in logicalRowIDs {
            if let receipt = modelStore.rowReceipt(for: rowID) {
                rowMetadata[rowID] = receipt
            }
        }
        var sectionMetadata = previous.sectionMetadata
        var sectionLayoutVersions = previous.sectionLayoutVersions
        for sectionID in sectionIDs {
            if let receipt = modelStore.sectionReceipt(for: sectionID) {
                sectionMetadata[sectionID] = receipt
                sectionLayoutVersions[sectionID] = receipt.layoutVersion
            }
        }
        lastCommittedModelReceipt = PTCollectionModelReceipt(
            revision: modelStore.revision,
            sectionIdentifiers: previous.sectionIdentifiers,
            rowIdentifiers: previous.rowIdentifiers,
            rowMetadata: rowMetadata,
            sectionLayoutVersions: sectionLayoutVersions,
            sectionMetadata: sectionMetadata
        )
        refreshCommittedPhysicalBindings()
    }

    // A visible-cell fast path can finish without a Diffable apply. Keep the
    // physical-slot receipt current in that case as well; otherwise the next
    // content refresh compares against an older logical occupant and may
    // reload a slot that was already rebound successfully.
    private func refreshCommittedPhysicalBindings() {
        let snapshot = diffableDataSource.snapshot()
        lastCommittedPhysicalBindings = physicalBindings(for: snapshot,
                                                         receipt: lastCommittedModelReceipt)
        lastCommittedSectionIDs = Set(snapshot.sectionIdentifiers)
    }

    private func snapshotSection(at index: Int) -> PTSectionIdentifier? {
        let identifiers = diffableDataSource.snapshot().sectionIdentifiers
        guard identifiers.indices.contains(index) else { return nil }
        return identifiers[index]
    }

    // English: Apply one coalesced content batch without changing Diffable identities.
    // Español: Aplica un único lote de contenido combinado sin cambiar las identidades Diffable.
    // 中文：合并执行内容刷新，不改变 Diffable 身份。
    private func performContentRefresh(sectionIDs: Set<PTSectionIdentifier>,
                                       rowIDs: Set<PTRowIdentifier>,
                                       invalidateLayout: Bool,
                                       finish: @escaping @MainActor () -> Void) {
        let snapshot = diffableDataSource.snapshot()
        // Content requests are admitted with logical IDs. Resolve them against
        // the current physical projection at execution time and discard IDs
        // that are no longer displayed. Passing a stale logical ID directly to
        // Diffable can otherwise reload an unrelated occupant after a delete or
        // an infinite-projection rotation.
        var affectedPhysicalIDs = Set<PTRowIdentifier>()
        var logicalIDs = rowIDs
        for sectionID in sectionIDs {
            logicalIDs.formUnion(modelStore.rowIdentifiers(in: sectionID))
        }
        for logicalID in logicalIDs {
            let physicalIDs = presentationAdapter.isActive
                ? presentationAdapter.physicalIDs(for: logicalID)
                : [logicalID]
            for physicalID in physicalIDs where diffableDataSource.indexPath(for: physicalID) != nil {
                affectedPhysicalIDs.insert(physicalID)
            }
        }
        if cellConfigurationDiagnostics.isEnabled {
            let visibleRowIDs = affectedPhysicalIDs.filter { physicalID in
                guard let indexPath = diffableDataSource.indexPath(for: physicalID) else { return false }
                return collectionView.cellForItem(at: indexPath) != nil
            }
            cellConfigurationDiagnostics.request(Array(affectedPhysicalIDs), visible: Array(visibleRowIDs))
        }

        var invalidatedSections = Set(sectionIDs.compactMap(snapshot.indexOfSection))
        for physicalID in affectedPhysicalIDs {
            if let indexPath = diffableDataSource.indexPath(for: physicalID) {
                invalidatedSections.insert(indexPath.section)
            }
        }
        if invalidateLayout {
            for section in invalidatedSections where snapshot.sectionIdentifiers.indices.contains(section) {
                clearWaterfallCache(section: section)
                markSectionDirty(section)
            }
            collectionView.collectionViewLayout.invalidateLayout()
        }

        guard !affectedPhysicalIDs.isEmpty else {
            // The logical model mutation may still be valid while the row is
            // outside the current projection. Keep the receipt in sync even
            // when UIKit has no physical item to touch.
            commitContentReceipt(rowIDs: logicalIDs, sectionIDs: sectionIDs)
            cellConfigurationDiagnostics.finish(operationID: updateCoordinator.activeOperationID, kind: .content)
            finish()
            return
        }

        // A reuse signature change is structural for the cell, even when the
        // logical row ID is stable. Keep the direct visible fast path for pure
        // content changes and let Diffable reload class-changing rows.
        let rowsRequiringCellReload = Set(affectedPhysicalIDs.filter { physicalID in
            let logicalID = logicalRowIdentifier(for: physicalID)
            guard let previous = lastCommittedModelReceipt?.rowMetadata[logicalID],
                  let current = modelStore.resolvedRow(logicalID) else { return false }
            return previous.reuseID != current.reuseID
                || previous.cellClassSignature != PTCollectionModelReceipt.cellClassSignature(for: current)
                || previous.nibName != current.nibName
        })
        let directlyConfigured = reconfigureVisibleCells(for: Array(affectedPhysicalIDs.subtracting(rowsRequiringCellReload)))
        let remainingIDs = affectedPhysicalIDs.filter { !directlyConfigured.contains($0) }
        guard !remainingIDs.isEmpty else {
            if invalidateLayout {
                collectionView.collectionViewLayout.invalidateLayout()
            }
            commitContentReceipt(rowIDs: logicalIDs, sectionIDs: sectionIDs)
            cellConfigurationDiagnostics.finish(operationID: updateCoordinator.activeOperationID, kind: .content)
            finish()
            return
        }

        let reloadIDs = remainingIDs.filter { rowsRequiringCellReload.contains($0) }
        let reconfigureIDs = remainingIDs.filter { !rowsRequiringCellReload.contains($0) }
        applySnapshot(snapshot,
                      animatingDifferences: contentAnimationEnabled,
                      invalidatesOrthogonalGeometry: false,
                      intent: PTCollectionSnapshotApplyIntent(
                        reloadPhysicalRowIDs: reloadIDs,
                        reconfigurePhysicalRowIDs: reconfigureIDs
                      )) { [weak self] in
            guard let self else {
                finish()
                return
            }
            if invalidateLayout {
                self.collectionView.collectionViewLayout.invalidateLayout()
            }
            self.commitContentReceipt(rowIDs: logicalIDs, sectionIDs: sectionIDs)
            finish()
        }
    }
    
    public func cornerPosition(row: Int, count: Int) -> CornerPosition {
        if count == 1 { return .single }
        if row == 0 { return .top }
        if row == count - 1 { return .bottom }
        return .middle
    }
    
    public func hideIndicator() {
        UIView.animate(withDuration: PTUIAccessibility.animationDuration(0.2)) {
            self.indicator.alpha = 0
        }
    }
    
    public func clearLayoutCaches() {
        self.layoutCache.removeAll()
        self.heightCache.removeAll()
        self.waterfallCache.removeAll()
        self.fallbackLayouts.removeAll()
    }

    // English: Invalidate cached layout metrics for external modules after changing the runtime layout.
    // Español: Invalida las métricas de diseño en caché para módulos externos tras cambiar el diseño en tiempo de ejecución.
    // 中文：外部模块修改运行时布局后，统一使缓存的布局指标失效。
    @MainActor
    public func invalidateRuntimeLayout() {
        runtimeLayoutRevision &+= 1
        clearLayoutCaches()
        contentCollectionView.collectionViewLayout.invalidateLayout()
    }
}

//MARK: 触摸事件
extension PTCollectionView {
    open override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let view = super.hitTest(point, with: event)

        if view == self {
            if let indexConfig = viewConfig.indexConfig {
                let rect = CGRect(x: self.frame.size.width - indexConfig.itemSize.width, y: layerTopSpacing, width: indexConfig.itemSize.width, height: self.frame.size.height - layerTopSpacing * 2)
                if rect.contains(point) {
                    return self
                } else {
                    return nil
                }
            }
            return view
        } else {
            return view
        }
    }
}

//MARK: KVO相关
extension PTCollectionView {
    private func handleScrollUpdate() {
        guard let section = findCurrentSectionFast(),
              let config = viewConfig.indexConfig else { return }
        guard section != lastIndexedSection else {
            showIndicator(at: section)
            return
        }
        if let oldSection = lastIndexedSection {
            indexItemViews[oldSection]?.update(selected: false, config: config)
        }
        indexItemViews[section]?.update(selected: true, config: config)
        lastIndexedSection = section
        showIndicator(at: section)
    }
    
    private func findCurrentSectionFast() -> Int? {
        let indexPaths = collectionView.indexPathsForVisibleItems
        guard !indexPaths.isEmpty else { return nil }
        return indexPaths.min()?.section
    }
    
    func throttleScrollUpdate() {
        guard isTouched == false,
              viewConfig.sideIndexTitles?.isEmpty == false,
              viewConfig.indexConfig != nil else { return }
        
        // 取消之前的任务
        scrollDebounceTask?.cancel()
        
        // 创建新的 Task
        scrollDebounceTask = Task { @MainActor [weak self] in
            do {
                // 延迟 0.05 秒 (50 毫秒 = 50,000,000 纳秒)
                try await Task.sleep(nanoseconds: 50_000_000)
                guard !Task.isCancelled else { return }
                self?.handleScrollUpdate()
            } catch {
                // 任务被取消会抛出 CancellationError，直接忽略
            }
        }
    }
}

//MARK: Waterfall相关
extension PTCollectionView {
    func heightCacheKey(for row: PTRowIdentifier,
                        width: CGFloat,
                        sectionLayoutRevision: Int? = nil,
                        geometrySignature: UInt64 = 0) -> HeightCacheKey {
        let location = modelStore.rowLocation(for: row)
        let rowModel = modelStore.resolvedRow(row)
        let effectiveSectionRevision = UInt64(truncatingIfNeeded: sectionLayoutRevision ?? 0)
        let trait = collectionView.traitCollection
        let traitSignature = [
            trait.preferredContentSizeCategory.rawValue,
            String(trait.userInterfaceStyle.rawValue),
            String(trait.accessibilityContrast.rawValue),
            String(trait.horizontalSizeClass.rawValue),
            String(trait.verticalSizeClass.rawValue),
            String(effectiveUserInterfaceLayoutDirection.rawValue)
        ].joined(separator: "|")
        let displayScale = max(1, collectionView.window?.screen.scale ?? trait.displayScale)
        return HeightCacheKey(
            id: row.diffId,
            sectionIdentifier: location?.section.rawValue ?? "",
            rowIndex: location?.position ?? 0,
            width: PTCollectionLayoutGeometry.finite(width),
            displayScale: displayScale,
            traitSignature: traitSignature,
            layoutRevision: runtimeLayoutRevision,
            sectionLayoutRevision: effectiveSectionRevision,
            contentRevision: modelStore.contentRevision(for: row),
            geometrySignature: geometrySignature,
            measurementSignature: measurementSignature(for: rowModel))
    }

    private func measurementSignature(for row: PTRows?) -> UInt64 {
        guard let row else { return 1 }
        var hasher = Hasher()
        hasher.combine(row.reuseID)
        hasher.combine(row.nibName)
        hasher.combine(PTCollectionModelReceipt.cellClassSignature(for: row))
        // Content revision is a separate cache-key field. This signature is
        // intentionally structural and remains non-zero even for legacy rows
        // whose diffHash defaults to zero.
        let signature = UInt64(truncatingIfNeeded: hasher.finalize())
        return signature == 0 ? 1 : signature
    }
}

//MARK: DIFF
extension PTCollectionView {

    private func markSectionDirty(_ section: Int) {
        let snapshot = self.diffableDataSource.snapshot()
        guard section >= 0, section < snapshot.sectionIdentifiers.count else { return }
        resolvedSection(snapshot.sectionIdentifiers[section]).layoutVersion += 1
    }
            
    @MainActor public func showCollectionDetail(collectionData:[PTSection],
                                                animated: Bool = true,
                                                animation: PTDiffAnimation = .default,
                                                finishTask:PTCollectionCallback? = nil) {
        showCollectionDetail(collectionData: collectionData, animated: animated, animation: animation,
                             reconfigureUnchanged: true, finishTask: finishTask)
    }

    /// Opt-in revision-based reconfiguration for clients with immutable row revisions.
    @MainActor public func showCollectionDetail(collectionData: [PTSection],
                                               animated: Bool = true,
                                               animation: PTDiffAnimation = .default,
                                               reconfigureUnchanged: Bool,
                                               finishTask: PTCollectionCallback? = nil) {
        guard validateSections(collectionData) else {
            finishTask?(collectionView)
            return
        }

        let admittedRefreshAnchor = viewConfig.scrollConfiguration.paging.preservesVisibleRowOnUpdates
            ? currentPageContext?.rowID
            : nil
        updateCoordinator.enqueue(name: "replaceData",
                                  cancellationCompletion: { [weak self] in
                                      guard let self else { return }
                                      finishTask?(self.collectionView)
                                  }) { [weak self, admittedRefreshAnchor] finish in
            guard let self else {
                finish()
                return
            }

            let buildToken = self.performanceDiagnostics.begin(.snapshotBuild)
            let previousSnapshot = self.diffableDataSource.snapshot()
            let previousReceipt = self.lastCommittedModelReceipt
            if !reconfigureUnchanged,
               previousReceipt?.isComplete == true,
               previousReceipt?.matches(collectionData) == true {
                // The logical model and all geometry/reuse metadata are
                // unchanged. A second Diffable apply would only add work and
                // can disturb an active scroll position.
                self.performanceDiagnostics.end(buildToken)
                finishTask?(self.collectionView)
                finish()
                return
            }
            self.advanceSmartPrefetchGeneration(resetNoMoreData: true)
            self.autoRegisterIfNeeded(sections: collectionData)
            let preservesVisibleRow = self.viewConfig.scrollConfiguration.paging.preservesVisibleRowOnUpdates
                && previousSnapshot.numberOfItems > 0
            let preservedRowID = preservesVisibleRow
                ? (admittedRefreshAnchor ?? self.currentPageContext?.rowID)
                : nil
            let fallbackPage = preservesVisibleRow ? self.currentPage : nil
            let previousSectionIdentifiers = Set(previousReceipt?.sectionIdentifiers
                ?? previousSnapshot.sectionIdentifiers)
            let previousRowIdentifiers = Set(previousReceipt?.rowIdentifiers
                ?? previousSnapshot.itemIdentifiers.map { self.logicalRowIdentifier(for: $0) })
            #if DEBUG
            let nextSectionIdentifiers = Set(collectionData.map { PTSectionIdentifier($0.identifier) })
            let nextRowIdentifiers = Set(collectionData
                .flatMap { $0.rows ?? [] }
                .map { PTRowIdentifier($0.diffId) })
            if !previousSectionIdentifiers.isEmpty,
               previousSectionIdentifiers.isDisjoint(with: nextSectionIdentifiers),
               previousRowIdentifiers.isDisjoint(with: nextRowIdentifiers) {
                // English: Stable identity churn disables predictable Diffable animations and content refreshes.
                // Español: Cambiar todas las identidades impide animaciones y refrescos Diffable predecibles.
                // 中文：连续替换全部身份会破坏可预测的 Diffable 动画和内容刷新。
                PTNSLogConsole("[PTCollection] identity churn warning: all section and row identities changed")
            }
            #endif
            guard self.modelStore.replace(collectionData) else {
                self.reportUpdateError(.duplicateSectionIdentifier("replaceData"))
                self.performanceDiagnostics.end(buildToken)
                finishTask?(self.collectionView)
                finish()
                return
            }
            self.lastPrefetchRowID = nil
            self.lastPrefetchModelRevision = 0
            self.photoPrefetchCoordinator.removeAll()
            self.layoutCache.removeAll()
            self.heightCache.removeAll()
            self.waterfallCache.removeAll()
            self.fallbackLayouts.removeAll()

            var intent = PTCollectionSnapshotApplyIntent()
            let hasTrustedPreviousReceipt = previousReceipt?.isComplete == true
            for section in collectionData {
                let sectionID = PTSectionIdentifier(section.identifier)
                guard previousSectionIdentifiers.contains(sectionID) else { continue }
                if !hasTrustedPreviousReceipt {
                    intent.reloadSectionIDs.insert(sectionID)
                } else if let previous = previousReceipt?.sectionMetadata[sectionID],
                          previous != PTCollectionModelReceipt.sectionReceipt(for: section) {
                    intent.reloadSectionIDs.insert(sectionID)
                }
                for row in section.rows ?? [] {
                    let rowID = PTRowIdentifier(row.diffId)
                    guard previousRowIdentifiers.contains(rowID) else { continue }
                    guard let previous = previousReceipt?.rowMetadata[rowID] else {
                        // A partial receipt cannot prove that the row is
                        // unchanged, so preserve the legacy conservative path.
                        intent.reconfigureLogicalRowIDs.insert(rowID)
                        continue
                    }
                    if reconfigureUnchanged || !hasTrustedPreviousReceipt {
                        intent.reconfigureLogicalRowIDs.insert(rowID)
                    } else if previous.diffHash != row.diffHash {
                        intent.reconfigureLogicalRowIDs.insert(rowID)
                    }
                }
            }
            let snapshot = self.configurePresentation(for: collectionData,
                                                      preservingRowID: preservedRowID,
                                                      fallbackPage: fallbackPage)

            self.applySnapshot(snapshot,
                               animatingDifferences: animated && self.structureAnimationEnabled,
                               intent: intent) {
                self.performanceDiagnostics.end(buildToken)
                finishTask?(self.collectionView)
                finish()
            }
        }
    }
    
    public func clearAllData(finishTask:PTCollectionCallback? = nil) {
        updateCoordinator.enqueue(name: "clearData",
                                  cancellationCompletion: { [weak self] in
                                      guard let self else { return }
                                      finishTask?(self.collectionView)
                                  }) { [weak self] finish in
            guard let self else {
                finish()
                return
            }

            self.lastPrefetchRowID = nil
            self.lastPrefetchModelRevision = 0
            self.photoPrefetchCoordinator.removeAll()
            self.layoutCache.removeAll()
            self.heightCache.removeAll()
            self.waterfallCache.removeAll()
            self.fallbackLayouts.removeAll()
            self.advanceSmartPrefetchGeneration(resetNoMoreData: true)
            self.modelStore.replace([])
            self.presentationAdapter.reset()
            self.effectiveScrollStyle = self.viewConfig.scrollConfiguration.style
            self.totalPages = 0
            self.currentPage = 0
            self.didSetInitialPage = false

            var snapshot = PTCollectionIDSnapshot()
            snapshot.deleteAllItems()
            let animated = self.structureAnimationEnabled
            self.applySnapshot(snapshot, animatingDifferences: animated) {
                finishTask?(self.collectionView)
                finish()
            }
        }
    }

    private func copySection(_ source: PTSection, rows: [PTRows]?) -> PTSection {
        let copy = PTSection(identifier: source.identifier,
                             headerTitle: source.headerTitle,
                             headerID: source.headerID,
                             footerID: source.footerID,
                             footerHeight: source.footerHeight,
                             headerHeight: source.headerHeight,
                             rows: rows,
                             headerDataModel: source.headerDataModel,
                             footerDataModel: source.footerDataModel)
        copy.layoutVersion = source.layoutVersion
        copy.footerClass = source.footerClass
        copy.headerClass = source.headerClass
        copy.decorationBackgroundColor = source.decorationBackgroundColor
        copy.decorationCornerRadius = source.decorationCornerRadius
        copy.decorationBackgroundImage = source.decorationBackgroundImage
        copy.decorationShadowOpacity = source.decorationShadowOpacity
        copy.layoutConfiguration = source.layoutConfiguration
        return copy
    }

    private func commitModelStoreStructure(animated: Bool,
                                           preservingRowID: PTRowIdentifier?,
                                           fallbackPage: Int?,
                                           resetNoMoreData: Bool,
                                           preservesSmartPrefetchToken: Bool = false,
                                           completion: PTCollectionMainActorTask?,
                                           finish: @escaping @MainActor () -> Void) {
        if !preservesSmartPrefetchToken {
            advanceSmartPrefetchGeneration(resetNoMoreData: resetNoMoreData)
        }
        lastPrefetchRowID = nil
        lastPrefetchModelRevision = 0
        photoPrefetchCoordinator.removeAll()
        if !preservesSmartPrefetchToken {
            // Appending rows keeps the unaffected prefix checkpoint warm. A
            // replacement/delete still invalidates the whole waterfall proof.
            layoutCache.removeAll()
            heightCache.removeAll()
            waterfallCache.removeAll()
            fallbackLayouts.removeAll()
        }

        let sections = modelStore.resolvedSections(modelStore.sectionIdentifiers())
        autoRegisterIfNeeded(sections: sections)
        let snapshot = configurePresentation(for: sections,
                                             preservingRowID: preservingRowID,
                                             fallbackPage: fallbackPage)
        var intent = PTCollectionSnapshotApplyIntent()
        if let previousReceipt = lastCommittedModelReceipt {
            let currentReceipt = modelStore.makeReceipt()
            for (rowID, currentRow) in currentReceipt.rowMetadata {
                if previousReceipt.rowMetadata[rowID] != currentRow {
                    intent.reconfigureLogicalRowIDs.insert(rowID)
                }
            }
        }
        applySnapshot(snapshot, animatingDifferences: animated, intent: intent) {
            completion?()
            finish()
        }
    }

    private func mainActorCompletion(_ completion: PTActionTask?) -> PTCollectionMainActorTask? {
        guard let completion else { return nil }
        return { completion() }
    }

    // English: Replace one section's rows while preserving the section identity and its surrounding collection state.
    // Español: Sustituye las filas de una sección conservando su identidad y el estado del resto de la colección.
    // 中文：替换单个 Section 的 Row，同时保留 Section 身份和其他列表状态。
    public func replaceRows(in section: Int,
                            with rows: [PTRows],
                            animated: Bool = true,
                            completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "replaceRows", kind: .structure, sections: [section]) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }
            let sectionIDs = self.modelStore.sectionIdentifiers()
            guard section >= 0, section < sectionIDs.count else {
                self.reportUpdateError(.invalidSectionIndex(section))
                completion?()
                finish()
                return
            }

            let sectionIdentifier = sectionIDs[section]
            guard let currentSection = self.modelStore.resolvedSection(sectionIdentifier) else {
                completion?()
                finish()
                return
            }
            let candidate = self.copySection(currentSection, rows: rows)
            candidate.layoutVersion += 1
            guard self.modelStore.update(section: candidate) else {
                self.reportUpdateError(.duplicateRowIdentifier("replaceRows"))
                completion?()
                finish()
                return
            }
            let preservedRowID = self.currentPageContext?.rowID
            let fallbackPage = self.currentPage
            self.commitModelStoreStructure(animated: animated && self.structureAnimationEnabled,
                                           preservingRowID: preservedRowID,
                                           fallbackPage: fallbackPage,
                                           resetNoMoreData: true,
                                           completion: self.mainActorCompletion(completion),
                                           finish: finish)
        }
    }

    /// 在指定的 IndexPath 插入新行
    /// - Parameters:
    ///   - rows: 需要插入的新数据数组
    ///   - indexPath: 目标位置 (会自动容错处理越界问题)
    ///   - completion: 动画完成后的回调
    public func insertRows(_ rows: [PTRows], at indexPath: IndexPath, completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "insertRows",
                                  cancellationCompletion: { @MainActor in completion?() }) { [weak self] finish in
            guard let self else {
                finish()
                return
            }

            let sectionIDs = self.modelStore.sectionIdentifiers()
            guard !rows.isEmpty,
                  indexPath.section >= 0,
                  indexPath.section < sectionIDs.count else {
                if indexPath.section < 0 || indexPath.section >= sectionIDs.count {
                    self.reportUpdateError(.invalidSectionIndex(indexPath.section))
                }
                completion?()
                finish()
                return
            }
            let sectionID = sectionIDs[indexPath.section]
            let currentRowsCount = self.modelStore.rowIdentifiers(in: sectionID).count
            guard indexPath.item >= 0, indexPath.item <= currentRowsCount else {
                self.reportUpdateError(.invalidRowIndex(section: indexPath.section, index: indexPath.item))
                completion?()
                finish()
                return
            }

            guard self.modelStore.insert(rows: rows, in: sectionID, at: indexPath.item) else {
                self.reportUpdateError(.duplicateRowIdentifier("insertRows"))
                completion?()
                finish()
                return
            }
            self.commitModelStoreStructure(animated: self.structureAnimationEnabled,
                                           preservingRowID: self.currentPageContext?.rowID,
                                           fallbackPage: self.currentPage,
                                           resetNoMoreData: false,
                                           completion: self.mainActorCompletion(completion),
                                           finish: finish)
        }
    }

    public func insertRows(_ rows:[PTRows],section:Int,completion:PTActionTask? = nil) {
        let legacyToken = activeLegacySmartPrefetchToken
        let legacyAdmissionSectionID: PTSectionIdentifier? = legacyToken.flatMap { _ in
            let sectionIDs = modelStore.sectionIdentifiers()
            guard sectionIDs.indices.contains(section) else { return nil }
            return sectionIDs[section]
        }
        updateCoordinator.enqueue(name: "appendRows",
                                  cancellationCompletion: { @MainActor [weak self] in
                                      if let self, let legacyToken {
                                          _ = self.finishSmartPrefetch(legacyToken)
                                      }
                                      completion?()
                                  }) { [weak self] finish in
            guard let self else {
                finish()
                return
            }

            let sectionID: PTSectionIdentifier
            if let legacyToken {
                // The old callback carries no request identity of its own.
                // Re-admit it at execution time using both the token's dataset
                // epoch and the stable Section ID captured before queuing. An
                // index that now points at another section must never receive
                // page A's rows after dataset B replaced the model.
                guard !rows.isEmpty,
                      self.isCurrentSmartPrefetchToken(legacyToken, allowingLegacy: true),
                      let admittedSectionID = legacyAdmissionSectionID,
                      self.modelStore.sectionIdentifiers().contains(admittedSectionID) else {
                    _ = self.finishSmartPrefetch(legacyToken)
                    completion?()
                    finish()
                    return
                }
                sectionID = admittedSectionID
            } else {
                let sectionIDs = self.modelStore.sectionIdentifiers()
                guard !rows.isEmpty, section >= 0, section < sectionIDs.count else {
                    if section < 0 || section >= sectionIDs.count {
                        self.reportUpdateError(.invalidSectionIndex(section))
                    }
                    completion?()
                    finish()
                    return
                }
                sectionID = sectionIDs[section]
            }

            guard self.modelStore.insert(rows: rows, in: sectionID, at: nil) else {
                self.reportUpdateError(.duplicateRowIdentifier("appendRows"))
                if let legacyToken { _ = self.finishSmartPrefetch(legacyToken) }
                completion?()
                finish()
                return
            }
            let commitCompletion: PTCollectionMainActorTask? = { [weak self] in
                if let self, let legacyToken {
                    _ = self.finishSmartPrefetch(legacyToken, committed: true)
                }
                completion?()
            }
            self.commitModelStoreStructure(animated: self.structureAnimationEnabled,
                                           preservingRowID: self.currentPageContext?.rowID,
                                           fallbackPage: self.currentPage,
                                           resetNoMoreData: false,
                                           preservesSmartPrefetchToken: legacyToken != nil,
                                           completion: commitCompletion,
                                           finish: finish)
        }
    }

    /// Appends a page only when the supplied token still owns the current
    /// smart-prefetch admission. A stale token is a no-op and never mutates the
    /// model store. Ordinary `insertRows(_:section:)` calls are intentionally
    /// separate and cannot consume a token-aware request.
    @nonobjc
    public func insertRows(_ rows: [PTRows],
                           section: Int,
                           using token: PTCollectionLoadMoreToken,
                           noMoreData: Bool = false,
                           completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "appendRows(token)",
                                  cancellationCompletion: { @MainActor [weak self] in
                                      if let self { _ = self.finishSmartPrefetch(token) }
                                      completion?()
                                  }) { [weak self] finish in
            guard let self else {
                finish()
                return
            }
            guard self.isCurrentSmartPrefetchToken(token) else {
                completion?()
                finish()
                return
            }

            let sectionIDs = self.modelStore.sectionIdentifiers()
            guard !rows.isEmpty, section >= 0, section < sectionIDs.count else {
                if section < 0 || section >= sectionIDs.count {
                    self.reportUpdateError(.invalidSectionIndex(section))
                }
                _ = self.finishSmartPrefetch(token)
                completion?()
                finish()
                return
            }

            let sectionID = sectionIDs[section]
            guard self.modelStore.insert(rows: rows, in: sectionID, at: nil) else {
                self.reportUpdateError(.duplicateRowIdentifier("appendRows(token)"))
                _ = self.finishSmartPrefetch(token)
                completion?()
                finish()
                return
            }

            let commitCompletion: PTCollectionMainActorTask? = { [weak self] in
                let committed = self?.finishSmartPrefetch(token,
                                                          committed: true,
                                                          noMoreData: noMoreData) ?? false
                if committed && noMoreData {
                    self?.collectionView.pt.footer?.endRefreshingWithNoMoreData()
                    self?.collectionView.pt.autoFooter?.endRefreshingWithNoMoreData()
                }
                completion?()
            }
            self.commitModelStoreStructure(animated: self.structureAnimationEnabled,
                                           preservingRowID: self.currentPageContext?.rowID,
                                           fallbackPage: self.currentPage,
                                           resetNoMoreData: false,
                                           preservesSmartPrefetchToken: true,
                                           completion: commitCompletion,
                                           finish: finish)
        }
    }

    public func insertSection(_ sections:[PTSection], afterIndex:Int? = nil,completion:PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "insertSections",
                                  cancellationCompletion: { @MainActor in completion?() }) { [weak self] finish in
            guard let self else {
                finish()
                return
            }
            guard !sections.isEmpty else {
                completion?()
                finish()
                return
            }

            let currentSectionIDs = self.modelStore.sectionIdentifiers()
            guard self.validateSections(sections) else {
                completion?()
                finish()
                return
            }
            if let index = afterIndex,
               index < 0 || index >= currentSectionIDs.count {
                self.reportUpdateError(.invalidSectionIndex(index))
                completion?()
                finish()
                return
            }
            let insertIndex = afterIndex.map { $0 + 1 } ?? currentSectionIDs.count
            guard self.modelStore.insert(sections: sections, at: insertIndex) else {
                self.reportUpdateError(.duplicateSectionIdentifier("insertSections"))
                completion?()
                finish()
                return
            }
            self.commitModelStoreStructure(animated: self.structureAnimationEnabled,
                                           preservingRowID: self.currentPageContext?.rowID,
                                           fallbackPage: self.currentPage,
                                           resetNoMoreData: false,
                                           completion: self.mainActorCompletion(completion),
                                           finish: finish)
        }
    }
    
    public func deleteRows(_ rows: [PTRows], from section: Int, completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "deleteRows",
                                  cancellationCompletion: { @MainActor in completion?() }) { [weak self] finish in
            guard let self else {
                finish()
                return
            }
            let sectionIDs = self.modelStore.sectionIdentifiers()
            guard section >= 0, section < sectionIDs.count else {
                self.reportUpdateError(.invalidSectionIndex(section))
                completion?()
                finish()
                return
            }

            let sectionID = sectionIDs[section]
            let rowIDs = rows.map { PTRowIdentifier($0.diffId) }
            guard self.modelStore.remove(rows: rowIDs, from: sectionID) else {
                self.reportUpdateError(.duplicateRowIdentifier("deleteRows"))
                completion?()
                finish()
                return
            }
            self.commitModelStoreStructure(animated: self.structureAnimationEnabled,
                                           preservingRowID: self.currentPageContext?.rowID,
                                           fallbackPage: self.currentPage,
                                           resetNoMoreData: false,
                                           completion: self.mainActorCompletion(completion),
                                           finish: finish)
        }
    }

    public func deleteSectionsRows(_ rowsMap: [Int: [PTRows]], completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "deleteSectionRows",
                                  cancellationCompletion: { @MainActor in completion?() }) { [weak self] finish in
            guard let self else {
                finish()
                return
            }
            let sectionIDs = self.modelStore.sectionIdentifiers()
            var removals: [PTSectionIdentifier: [PTRowIdentifier]] = [:]
            for (sectionIndex, rows) in rowsMap {
                guard sectionIndex >= 0, sectionIndex < sectionIDs.count else {
                    self.reportUpdateError(.invalidSectionIndex(sectionIndex))
                    completion?()
                    finish()
                    return
                }
                removals[sectionIDs[sectionIndex]] = rows.map { PTRowIdentifier($0.diffId) }
            }
            guard !removals.isEmpty, self.modelStore.remove(rowsBySection: removals) else {
                self.reportUpdateError(.duplicateRowIdentifier("deleteSectionRows"))
                completion?()
                finish()
                return
            }
            self.commitModelStoreStructure(animated: self.structureAnimationEnabled,
                                           preservingRowID: self.currentPageContext?.rowID,
                                           fallbackPage: self.currentPage,
                                           resetNoMoreData: false,
                                           completion: self.mainActorCompletion(completion),
                                           finish: finish)
        }
    }
    
    public func deleteSections(_ sections: [PTSection], completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "deleteSections",
                                  cancellationCompletion: { @MainActor in completion?() }) { [weak self] finish in
            guard let self else {
                finish()
                return
            }
            let sectionIDs = sections.map { PTSectionIdentifier($0.identifier) }
            guard !sectionIDs.isEmpty, self.modelStore.remove(sections: sectionIDs) else {
                self.reportUpdateError(.duplicateSectionIdentifier("deleteSections"))
                completion?()
                finish()
                return
            }
            self.commitModelStoreStructure(animated: self.structureAnimationEnabled,
                                           preservingRowID: self.currentPageContext?.rowID,
                                           fallbackPage: self.currentPage,
                                           resetNoMoreData: false,
                                           completion: self.mainActorCompletion(completion),
                                           finish: finish)
        }
    }
}

//MARK: Layout
extension PTCollectionView {
    func comboLayout() -> UICollectionViewCompositionalLayout {
        let layoutConfiguration = UICollectionViewCompositionalLayoutConfiguration()
        let requestedStyle = viewConfig.scrollConfiguration.style
        layoutConfiguration.scrollDirection = requestedStyle.isHorizontal ? .horizontal : .vertical
        let layout = UICollectionViewCompositionalLayout(sectionProvider: { [weak self] section, environment in
            guard let self else {
                return PTCollectionView.makeFallbackLayoutSection()
            }
            return self.generateSection(section: section, environment: environment)
        }, configuration: layoutConfiguration)
        switch viewConfig.decorationItemsType {
        case .Custom:
            viewConfig.decorationModel?.forEach { value in
                guard let decorationClass = value.decorationClass,
                      let decorationID = value.decorationID,
                      !decorationID.isEmpty else { return }
                layout.register(decorationClass, forDecorationViewOfKind: decorationID)
            }
        case .Normal,.Corner:
            layout.register(PTBaseDecorationView.self, forDecorationViewOfKind: PTBaseDecorationView.ID)
        default:break
        }
        return layout
    }
    
    // English: Native repeated groups keep the item tree proportional to the
    // template (columns/rows) instead of creating one custom geometry item per row.
    // 中文：Normal/Grid/Horizontal 使用原生 repeated group，Item 树只与模板规模相关。
    private func nativeNormalGroup(itemHeight: CGFloat,
                                   itemOriginalX: CGFloat) -> NSCollectionLayoutGroup {
        let height = PTCollectionLayoutGeometry.dimension(itemHeight)
        let horizontalInset = max(0, PTCollectionLayoutGeometry.finite(itemOriginalX))
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                              heightDimension: .absolute(height)))
        // Normal rows are repeated by the section. Their top/bottom spacing
        // therefore belongs to the section, not to every repeated group.
        let group = NSCollectionLayoutGroup.vertical(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                                          heightDimension: .absolute(height)),
                                                     subitems: [item])
        group.contentInsets = NSDirectionalEdgeInsets(top: 0,
                                                       leading: horizontalInset,
                                                       bottom: 0,
                                                       trailing: horizontalInset)
        return group
    }

    private func nativeGridGroup(rowCount: Int,
                                 width: CGFloat,
                                 itemHeight: CGFloat,
                                 columnCount: Int,
                                 itemOriginalX: CGFloat,
                                 topContentSpace: CGFloat,
                                 bottomContentSpace: CGFloat,
                                 itemLeadingSpace: CGFloat,
                                 itemTrailingSpace: CGFloat) -> NSCollectionLayoutGroup {
        _ = rowCount
        // Keep the configured column geometry even for a partial last row.
        // Clamping to the current item count makes a one-item section expand
        // into a full-width cell and changes the layout contract.
        let columns = max(1, columnCount)
        let safeWidth = PTCollectionLayoutGeometry.dimension(width)
        let inset = max(0, PTCollectionLayoutGeometry.finite(itemOriginalX))
        let leading = max(0, PTCollectionLayoutGeometry.finite(itemLeadingSpace))
        let vertical = max(0, PTCollectionLayoutGeometry.finite(itemTrailingSpace))
        let height = PTCollectionLayoutGeometry.dimension(itemHeight)
        let itemWidth = PTCollectionLayoutGeometry.dimension((safeWidth - inset * 2 - CGFloat(columns - 1) * leading) / CGFloat(columns))
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(itemWidth),
                                                                              heightDimension: .absolute(height)))
        let rowGroup = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                                                               heightDimension: .absolute(height)),
                                                          repeatingSubitem: item,
                                                          count: columns)
        rowGroup.interItemSpacing = .fixed(leading)
        // Compositional Layout repeats a one-row group for the section. Building
        // a vertical group with `ceil(itemCount / columns)` subgroups here made
        // the full section geometry depend on the current snapshot and created
        // an unnecessarily large layout object for 10K-item grids.
        rowGroup.contentInsets = NSDirectionalEdgeInsets(top: 0,
                                                          leading: inset,
                                                          bottom: 0,
                                                          trailing: inset)
        _ = topContentSpace
        _ = bottomContentSpace
        _ = itemTrailingSpace
        _ = vertical
        return rowGroup
    }

    private func nativeHorizontalGroup(itemCount: Int,
                                       itemOriginalX: CGFloat,
                                       itemWidth: CGFloat,
                                       itemHeight: CGFloat,
                                       topContentSpace: CGFloat,
                                       bottomContentSpace: CGFloat,
                                       itemLeadingSpace: CGFloat) -> NSCollectionLayoutGroup {
        let count = max(1, itemCount)
        let inset = max(0, PTCollectionLayoutGeometry.finite(itemOriginalX))
        let width = PTCollectionLayoutGeometry.dimension(itemWidth)
        let height = PTCollectionLayoutGeometry.dimension(itemHeight)
        let spacing = max(0, PTCollectionLayoutGeometry.finite(itemLeadingSpace))
        let top = max(0, PTCollectionLayoutGeometry.finite(topContentSpace))
        let bottom = max(0, PTCollectionLayoutGeometry.finite(bottomContentSpace))
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(width),
                                                                              heightDimension: .absolute(height)))
        let groupWidth = inset + CGFloat(count) * width + CGFloat(max(0, count - 1)) * spacing
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(max(PTCollectionLayoutGeometry.minimumDimension, groupWidth)),
                                                                                             heightDimension: .absolute(height + top + bottom)),
                                                       repeatingSubitem: item,
                                                       count: count)
        group.interItemSpacing = .fixed(spacing)
        group.contentInsets = NSDirectionalEdgeInsets(top: top,
                                                       leading: inset,
                                                       bottom: bottom,
                                                       trailing: 0)
        return group
    }

    private func buildSection(sectionModel: PTSection,
                              sectionIndex: NSInteger,
                              environment: NSCollectionLayoutEnvironment,
                              callbackSectionIdentifier: PTSectionIdentifier,
                              callbackSnapshotRevision: UInt64,
                              callbackLayoutRevision: UInt64) -> NSCollectionLayoutSection {
        let screenWidth = environment.container.contentSize.width
        let usesItemSnap = viewConfig.scrollConfiguration.paging.snapMode == .item
            && !viewConfig.scrollConfiguration.style.isInfinite
        if viewConfig.scrollConfiguration.style != .normal && !usesItemSnap {
            let style = viewConfig.scrollConfiguration.style
            let horizontal = style.isHorizontal
            // Edge-to-edge pagers (including PTBannerView) own their whole
            // viewport. The default compositional safe-area reference can
            // otherwise shrink a 390 pt banner cell to 336 pt under a nav bar,
            // even when UIScrollView automatic inset adjustment is disabled.
            let fullViewport = collectionView.contentInsetAdjustmentBehavior == .never
            let viewport = collectionView.bounds.size
            let pageWidth = max(1, fullViewport && viewport.width > 0
                                ? viewport.width
                                : environment.container.contentSize.width)
            let pageHeight = max(1, fullViewport && viewport.height > 0
                                 ? viewport.height
                                 : (environment.container.contentSize.height > 0
                                    ? environment.container.contentSize.height
                                    : viewConfig.itemHeight))
            let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                   heightDimension: .fractionalHeight(1))
            let item = NSCollectionLayoutItem(layoutSize: itemSize)
            // An absolute viewport height avoids resolving fractionalHeight
            // against the layout environment's safe-area-reduced content size.
            let groupSize = NSCollectionLayoutSize(
                widthDimension: horizontal ? .absolute(pageWidth) : .fractionalWidth(1),
                heightDimension: fullViewport || !horizontal ? .absolute(pageHeight) : .fractionalHeight(1))
            let group: NSCollectionLayoutGroup = horizontal
                ? NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, subitems: [item])
                : NSCollectionLayoutGroup.vertical(layoutSize: groupSize, subitems: [item])
            let pageSection = NSCollectionLayoutSection(group: group)
            pageSection.interGroupSpacing = 0
            pageSection.contentInsets = .zero
            if fullViewport {
                // The default is .automatic, which inherits .safeArea from
                // UICollectionViewCompositionalLayoutConfiguration.
                pageSection.contentInsetsReference = .none
            }
            pageSection.orthogonalScrollingBehavior = .none
            return pageSection
        }
        let behavior = viewConfig.collectionViewBehavior
        let sectionLayout = sectionModel.layoutConfiguration
        var sectionInsets = sectionLayout?.contentInsets ?? viewConfig.sectionEdges
        let hasExplicitSectionInsets = sectionLayout?.contentInsets != nil
        if viewConfig.decorationItemsType == .Custom,
           let resetInsets = decorationCustomLayoutInsetReset?(sectionIndex, sectionModel) {
            sectionInsets = resetInsets
        }
        // Absolute item geometry must be calculated in the width that remains
        // after section insets are applied. Using the full environment width
        // here makes Grid/Tag/Waterfall cells overflow on inset sections.
        let availableWidth = max(PTCollectionLayoutGeometry.minimumDimension,
                                 PTCollectionLayoutGeometry.finite(screenWidth)
                                    - max(0, sectionInsets.leading)
                                    - max(0, sectionInsets.trailing))
        let itemHeight = sectionLayout?.itemHeight.flatMap { value -> CGFloat? in
            switch value {
            case .fixed(let height), .estimated(let height): return max(1, height)
            }
        } ?? viewConfig.itemHeight
        let usesEstimatedItemHeight: Bool = {
            guard let value = sectionLayout?.itemHeight else { return false }
            if case .estimated = value { return true }
            return false
        }()
        let topContentSpace = sectionLayout?.topSpacing ?? viewConfig.contentTopSpace
        let bottomContentSpace = sectionLayout?.bottomSpacing ?? viewConfig.contentBottomSpace
        // English: Section content insets are outer edges; cellLeadingSpace remains item spacing.
        // Español: Los insets de sección son bordes exteriores; cellLeadingSpace conserva el espaciado del item.
        // 中文：Section contentInsets 只表示外边距，cellLeadingSpace 继续表示 Cell 间距。
        let itemLeadingSpace = viewConfig.cellLeadingSpace
        let itemTrailingSpace = sectionLayout?.interGroupSpacing ?? viewConfig.cellTrailingSpace
        let group: NSCollectionLayoutGroup
        
        switch viewConfig.viewType {
        case .Gird:
            group = nativeGridGroup(rowCount: sectionModel.rows?.count ?? 0,
                                    width: availableWidth,
                                    itemHeight: itemHeight,
                                    columnCount: viewConfig.rowCount,
                                    itemOriginalX: viewConfig.itemOriginalX,
                                    topContentSpace: topContentSpace,
                                    bottomContentSpace: bottomContentSpace,
                                    itemLeadingSpace: itemLeadingSpace,
                                    itemTrailingSpace: itemTrailingSpace)
        case .Normal:
            if usesEstimatedItemHeight {
                let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                  heightDimension: .estimated(itemHeight))
                let item = NSCollectionLayoutItem(layoutSize: size)
                let groupSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                                       heightDimension: .estimated(itemHeight))
                let estimatedGroup = NSCollectionLayoutGroup.vertical(layoutSize: groupSize,
                                                                       subitems: [item])
                estimatedGroup.contentInsets = NSDirectionalEdgeInsets(
                    top: 0,
                    leading: max(0, PTCollectionLayoutGeometry.finite(viewConfig.itemOriginalX)),
                    bottom: 0,
                    trailing: max(0, PTCollectionLayoutGeometry.finite(viewConfig.itemOriginalX)))
                group = estimatedGroup
            } else {
                group = nativeNormalGroup(itemHeight: itemHeight,
                                          itemOriginalX: viewConfig.itemOriginalX)
            }
        case .WaterFall:
            if let waterFall = waterFallLayout {
                let waterfallRowIDs = (sectionModel.rows ?? []).map { PTRowIdentifier($0.diffId) }
                let waterfallGeometrySignature = waterfallConfigurationSignature(
                    width: availableWidth,
                    rowCount: max(1, viewConfig.rowCount),
                    itemOriginalX: viewConfig.itemOriginalX,
                    topContentSpace: topContentSpace,
                    bottomContentSpace: bottomContentSpace,
                    itemSpace: itemLeadingSpace,
                    itemTrailingSpace: itemTrailingSpace)
                let result = buildWaterfallItems(
                    section: sectionIndex,
                    sectionIdentifier: PTSectionIdentifier(sectionModel.identifier),
                    rowIdentifiers: waterfallRowIDs,
                    // English: Keep one geometry item per Diffable row while preserving the legacy data-model callback.
                    // Español: Mantiene un elemento geométrico por fila Diffable y conserva el callback heredado del modelo.
                    // 中文：每个 Diffable 行都必须对应一个几何项，同时保留旧版回调接收数据模型的约定。
                    data: sectionModel.rows?.map { $0.dataModel ?? $0 } ?? [],
                    width: availableWidth,
                    config: viewConfig,
                    version: sectionModel.layoutVersion,
                    rowCount: viewConfig.rowCount,
                    itemOriginalX: viewConfig.itemOriginalX,
                    topContentSpace: topContentSpace,
                    bottomContentSpace: bottomContentSpace,
                    itemSpace: itemLeadingSpace,
                    itemTrailingSpace: itemTrailingSpace,
                    itemHeight: { [weak self] index, model in
                        guard let self, waterfallRowIDs.indices.contains(index) else {
                            return PTCollectionLayoutGeometry.dimension(waterFall(index, model))
                        }
                        let rowID = waterfallRowIDs[index]
                        let key = self.heightCacheKey(for: rowID,
                                                      width: availableWidth,
                                                      sectionLayoutRevision: sectionModel.layoutVersion,
                                                      geometrySignature: waterfallGeometrySignature)
                        if let cached = self.heightCache.get(forKey: key) {
                            self.performanceDiagnostics.increment(.layoutCacheHit)
                            return PTCollectionLayoutGeometry.dimension(CGFloat(cached.doubleValue))
                        }
                        self.performanceDiagnostics.increment(.layoutCacheMiss)
                        let height = PTCollectionLayoutGeometry.dimension(waterFall(index, model))
                        self.heightCache.set(NSNumber(value: Double(height)), forKey: key, cost: 1)
                        return height
                    }
                )

                let groupSize = NSCollectionLayoutSize(
                    widthDimension: .absolute(PTCollectionLayoutGeometry.dimension(availableWidth)),
                    heightDimension: .absolute(max(PTCollectionLayoutGeometry.minimumDimension, result.height))
                )

                group = NSCollectionLayoutGroup.custom(layoutSize: groupSize) { _ in
                    result.items
                }
            } else {
                if !didReportWaterfallFallbackLayout {
                    didReportWaterfallFallbackLayout = true
                    PTNSLogConsole("Warning: Waterfall layout requires waterFallLayout. Falling back to a safe group.")
                }
                group = oneSquareGroup()
            }
        case .Horizontal:
                group = nativeHorizontalGroup(itemCount: sectionModel.rows?.count ?? 0,
                                              itemOriginalX: viewConfig.itemOriginalX,
                                              itemWidth: viewConfig.itemWidth,
                                              itemHeight: itemHeight,
                                              topContentSpace: topContentSpace,
                                              bottomContentSpace: bottomContentSpace,
                                              itemLeadingSpace: itemLeadingSpace)
        case .HorizontalLayoutSystem:
                group = nativeHorizontalGroup(itemCount: sectionModel.rows?.count ?? 0,
                                              itemOriginalX: viewConfig.itemOriginalX,
                                              itemWidth: viewConfig.itemWidth,
                                              itemHeight: itemHeight,
                                              topContentSpace: topContentSpace,
                                              bottomContentSpace: bottomContentSpace,
                                              itemLeadingSpace: itemLeadingSpace)
        case .Tag:
            // Preserve one layout item per Diffable row. compactMap used to
            // drop rows whose dataModel was not a PTTagLayoutModel, leaving
            // the geometry count out of sync with the data source.
            let tags = (sectionModel.rows ?? []).map { row -> PTTagLayoutModel in
                if let model = row.dataModel as? PTTagLayoutModel {
                    return model
                }
                let placeholder = PTTagLayoutModel()
                placeholder.name = row.title
                return placeholder
            }
            // English: Use the layout environment width so tags recalculate after rotation or split view changes.
            // Español: Usa el ancho del entorno de diseño para recalcular las etiquetas tras rotación o cambios de Split View.
            // 中文：使用布局环境宽度，确保旋转或分屏尺寸变化后标签重新计算。
            group = UICollectionView.tagShowLayout(
                data: tags,
                screenWidth: availableWidth,
                itemOriginalX: viewConfig.itemOriginalX,
                itemHeight: itemHeight,
                topContentSpace: topContentSpace,
                bottomContentSpace: bottomContentSpace,
                itemLeadingSpace: itemLeadingSpace,
                itemTrailingSpace: itemTrailingSpace,
                itemContentSpace: viewConfig.tagCellContentSpace
            )
        case .Custom:
            if let customerLayoutWithEnvironment {
                group = customerLayoutWithEnvironment(sectionIndex, sectionModel, environment)
            } else if let customerLayout {
                group = customerLayout(sectionIndex, sectionModel)
            } else {
                group = oneSquareGroup()
            }
        }
        
        let groupOwnsContentSpacing: Bool = {
            switch viewConfig.viewType {
            case .Normal:
                // Normal's group is repeated once per row. Keep section
                // padding and row spacing on the section so top/bottom are
                // not multiplied by the number of cells.
                return false
            case .WaterFall, .Horizontal, .HorizontalLayoutSystem, .Tag:
                return true
            case .Gird:
                return false
            case .Custom:
                return false
            }
        }()

        // English: Apply content spacing once; supplementary height is never section padding.
        // Español: Aplica el espaciado de contenido una sola vez; la altura supplementary nunca es padding de sección.
        // 中文：内容间距只应用一次；Supplementary 高度不能再次充当 section 内边距。
        if !hasExplicitSectionInsets && !groupOwnsContentSpacing {
            sectionInsets.top += topContentSpace
            sectionInsets.bottom += bottomContentSpace
        }
        if viewConfig.viewType == .Gird, hasExplicitSectionInsets {
            // Grid now returns one repeated row template, so preserve the old
            // top/bottom content spacing once at section level even when the
            // caller supplied explicit outer insets.
            sectionInsets.top += topContentSpace
            sectionInsets.bottom += bottomContentSpace
        }

        let supplementaryItems: [NSCollectionLayoutBoundarySupplementaryItem]
        if viewConfig.customReuseViews, let items = customerReuseViews?(sectionIndex, sectionModel) {
            supplementaryItems = items
        } else {
            supplementaryItems = generateSupplementaryItems(sectionModel: sectionModel)
        }

        // English: Reserve header and footer spacing in the section itself so the gap is measurable.
        // Español: Reserva el espacio del header y footer dentro de la sección para que el hueco sea medible.
        // 中文：在 Section 本身预留 Header 和 Footer 间距，让间隔可被真实测量。
        let headerOwnsOffset = supplementaryItems.contains {
            $0.elementKind == UICollectionView.elementKindSectionHeader && abs($0.offset.y) > .ulpOfOne
        }
        let footerOwnsOffset = supplementaryItems.contains {
            $0.elementKind == UICollectionView.elementKindSectionFooter && abs($0.offset.y) > .ulpOfOne
        }

        // English: A custom supplementary offset is treated as caller-owned spacing, never stacked with the policy inset.
        // Español: Un offset supplementary personalizado pertenece al caller y nunca se acumula con el inset de política.
        // 中文：自定义 Supplementary 的 offset 由调用方负责，不能再与策略 inset 叠加。
        if supplementaryItems.contains(where: { $0.elementKind == UICollectionView.elementKindSectionHeader }) && !headerOwnsOffset {
            sectionInsets.top += max(0, sectionModel.layoutConfiguration?.headerSpacing ?? 0)
        }
        if supplementaryItems.contains(where: { $0.elementKind == UICollectionView.elementKindSectionFooter }) && !footerOwnsOffset {
            sectionInsets.bottom += max(0, sectionModel.layoutConfiguration?.footerSpacing ?? 0)
        }

        let laySection = NSCollectionLayoutSection(group: group)
        laySection.orthogonalScrollingBehavior = behavior
        if viewConfig.viewType == .Normal {
            laySection.interGroupSpacing = max(0, PTCollectionLayoutGeometry.finite(itemTrailingSpace))
        } else if viewConfig.viewType == .Gird {
            laySection.interGroupSpacing = max(0, PTCollectionLayoutGeometry.finite(itemTrailingSpace))
        }
        laySection.contentInsets = sectionInsets
        laySection.boundarySupplementaryItems = supplementaryItems
        
        laySection.decorationItems = generateDecorationItems(section: sectionIndex, sectionModel: sectionModel)
        
        // 🌟 修复注入：监听正交滚动 (Orthogonal Scrolling)
        if behavior != .none {
            laySection.visibleItemsInvalidationHandler = { [weak self] visibleItems, offset, env in
                guard let self = self else { return }
                guard self.orthogonalSnapshotRevision == callbackSnapshotRevision,
                      self.runtimeLayoutRevision == callbackLayoutRevision,
                      self.modelStore.sectionIndex(for: callbackSectionIdentifier) == sectionIndex else {
                    return
                }
                // English: Derive the page from the visible cell instead of the whole group width.
                // Español: Calcula la página desde la celda visible y no desde el ancho del grupo completo.
                // 中文：根据实际可见 Cell 计算页码，不能使用包含全部数据的 Group 宽度。
                let viewportWidth = env.container.contentSize.width.isFinite
                    ? max(1, env.container.contentSize.width)
                    : 1
                let viewportCenterX = offset.x + viewportWidth / 2
                let pageIndex = visibleItems
                    .filter { $0.representedElementCategory == .cell }
                    .min { lhs, rhs in
                        abs(lhs.frame.midX - viewportCenterX) < abs(rhs.frame.midX - viewportCenterX)
                    }?.indexPath.item
                let fallbackPage = PTCollectionPagingMath.roundedIndex(offset: offset.x,
                                                                         extent: viewportWidth)
                let resolvedPageIndex = pageIndex ?? max(0, fallbackPage ?? 0)
                // English: Deliver the settled page synchronously on UIKit's main-thread layout callback.
                // Español: Entrega la página estable de forma síncrona dentro del callback de layout de UIKit en el hilo principal.
                // 中文：在 UIKit 主线程布局回调中同步派发稳定页码，避免异步任务覆盖最新标题。
                self.orthogonalDidScroll?(sectionIndex, offset)
                // The scroll callback may synchronously reload/reorder the data source.
                // Re-check the captured identity before publishing the page callback.
                guard self.orthogonalSnapshotRevision == callbackSnapshotRevision,
                      self.runtimeLayoutRevision == callbackLayoutRevision,
                      self.modelStore.sectionIndex(for: callbackSectionIdentifier) == sectionIndex else {
                    return
                }
                let previous = self.orthogonalPageStates[callbackSectionIdentifier]
                guard previous?.snapshot != callbackSnapshotRevision
                    || previous?.layout != callbackLayoutRevision
                    || previous?.page != resolvedPageIndex else {
                    return
                }
                self.orthogonalPageStates[callbackSectionIdentifier] = (
                    snapshot: callbackSnapshotRevision,
                    layout: callbackLayoutRevision,
                    page: resolvedPageIndex
                )
                self.orthogonalPageDidChange?(sectionIndex, resolvedPageIndex)
            }
        }
        return laySection
    }
    
    fileprivate func generateSection(section: NSInteger, environment: NSCollectionLayoutEnvironment) -> NSCollectionLayoutSection {
        let snapshot = self.diffableDataSource.snapshot()
        guard section >= 0, section < snapshot.sectionIdentifiers.count else {
            if let fallback = fallbackLayouts[section] {
                return fallback
            }
            return NSCollectionLayoutSection(group: oneSquareGroup())
        }

        let sectionIdentifier = snapshot.sectionIdentifiers[section]
        let capturedSnapshotRevision = orthogonalSnapshotRevision
        let capturedLayoutRevision = runtimeLayoutRevision
        let sectionModel = resolvedSection(sectionIdentifier)
        let key = LayoutCacheKey(section: section,
                                 sectionIdentifier: sectionIdentifier,
                                 width: environment.container.contentSize.width,
                                 version: sectionModel.layoutVersion,
                                 layoutRevision: runtimeLayoutRevision,
                                 snapshotRevision: orthogonalSnapshotRevision)
        if let cache = layoutCache.get(forKey: key) {
            performanceDiagnostics.increment(.layoutCacheHit)
            return cache
        }
        performanceDiagnostics.increment(.layoutCacheMiss)

        let sectionLayout = buildSection(sectionModel: sectionModel,
                                         sectionIndex: section,
                                         environment: environment,
                                         callbackSectionIdentifier: PTSectionIdentifier(sectionIdentifier.rawValue),
                                         callbackSnapshotRevision: capturedSnapshotRevision,
                                         callbackLayoutRevision: capturedLayoutRevision)
        layoutCache.set(sectionLayout, forKey: key, cost: 1)
        fallbackLayouts[section] = sectionLayout
        return sectionLayout
    }
    
    private func oneSquareGroup() -> NSCollectionLayoutGroup {
        if !didReportFallbackLayout {
            didReportFallbackLayout = true
            // English: Report the fallback once to avoid logging during every layout pass.
            // Español: Informa del fallback una sola vez para evitar registros en cada pasada de diseño.
            // 中文：只记录一次兜底布局，避免每次布局都重复输出日志。
            PTNSLogConsole("Warning: CustomerLayout is nil. Fallback to 1x1 group.")
        }
        let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                              heightDimension: .absolute(1))
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let groupSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                               heightDimension: .absolute(1))
        return NSCollectionLayoutGroup.vertical(layoutSize: groupSize, subitems: [item])
    }

    // English: Provide a detached fallback when the compositional provider outlives its owner.
    // Español: Proporciona un fallback independiente cuando el provider composicional sobrevive a su propietario.
    // 中文：布局 Provider 生命周期超过列表对象时，返回独立的安全兜底布局。
    fileprivate static func makeFallbackLayoutSection() -> NSCollectionLayoutSection {
        // English: The detached fallback must still contain one valid item; an empty group can crash UIKit during layout resolution.
        // Español: El fallback separado debe contener un elemento válido; un grupo vacío puede hacer que UIKit falle al resolver el layout.
        // 中文：脱离宿主后的兜底布局仍必须包含一个有效 Item，空分组可能让 UIKit 在解析布局时崩溃。
        let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                               heightDimension: .absolute(1))
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let groupSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1),
                                               heightDimension: .absolute(1))
        let group = NSCollectionLayoutGroup.vertical(layoutSize: groupSize, subitems: [item])
        return NSCollectionLayoutSection(group: group)
    }

    private func generateSupplementaryItems(sectionModel: PTSection) -> [NSCollectionLayoutBoundarySupplementaryItem] {
        var supplementaryItems = [NSCollectionLayoutBoundarySupplementaryItem]()
        if !(sectionModel.headerReuseID ?? "").stringIsEmpty() {
            let headerSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .absolute(sectionModel.headerHeight ?? .leastNormalMagnitude)
            )
            
            let headerItem = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: headerSize,
                elementKind: UICollectionView.elementKindSectionHeader,
                alignment: .top,
                absoluteOffset: .zero
            )
            headerItem.contentInsets = .zero
            headerItem.pinToVisibleBounds = viewConfig.pinHeaderToVisibleBounds
            supplementaryItems.append(headerItem)
        }
        
        if !(sectionModel.footerReuseID ?? "").stringIsEmpty() {
            let footerSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1),
                heightDimension: .absolute(sectionModel.footerHeight ?? .leastNormalMagnitude)
            )

            let footerItem = NSCollectionLayoutBoundarySupplementaryItem(
                layoutSize: footerSize,
                elementKind: UICollectionView.elementKindSectionFooter,
                alignment: .bottom,
                absoluteOffset: .zero
            )
            footerItem.pinToVisibleBounds = viewConfig.pinFooterToVisibleBounds
            supplementaryItems.append(footerItem)
        }
        
        return supplementaryItems
    }

    private func generateDecorationItems(section: NSInteger, sectionModel: PTSection) -> [NSCollectionLayoutDecorationItem] {
        switch viewConfig.decorationItemsType {
        case .Custom:
            if let decorationInCollectionView = decorationInCollectionView?(section, sectionModel) {
                return decorationInCollectionView
            } else {
                return []
            }
        case .Normal,.Corner:
            let backItem = NSCollectionLayoutDecorationItem.background(elementKind: PTBaseDecorationView.ID)
            backItem.contentInsets = viewConfig.decorationItemsEdges
            return [backItem]
        default:
            return []
        }
    }

    func buildWaterfallItems(section: Int,
                             sectionIdentifier: PTSectionIdentifier? = nil,
                             rowIdentifiers: [PTRowIdentifier] = [],
                             data: [AnyObject],
                             width: CGFloat,
                             config: PTCollectionViewConfig,
                             version: Int,
                             rowCount: Int? = nil,
                             itemOriginalX: CGFloat? = nil,
                             topContentSpace: CGFloat? = nil,
                             bottomContentSpace: CGFloat? = nil,
                             itemSpace: CGFloat? = nil,
                             itemTrailingSpace: CGFloat? = nil,
                             itemHeight: (Int, AnyObject) -> CGFloat) -> (items: [NSCollectionLayoutGroupCustomItem], height: CGFloat) {
        let effectiveRowCount = max(1, rowCount ?? config.rowCount)
        let effectiveItemOriginalX = itemOriginalX ?? config.itemOriginalX
        let effectiveTopContentSpace = topContentSpace ?? config.contentTopSpace
        let effectiveBottomContentSpace = bottomContentSpace ?? config.contentBottomSpace
        let effectiveItemSpace = itemSpace ?? config.cellLeadingSpace
        let effectiveItemTrailingSpace = itemTrailingSpace ?? config.cellTrailingSpace
        let environment = waterfallEnvironmentSignature()
        let currentRowContentRevisions = rowIdentifiers.map { modelStore.contentRevision(for: $0) }
        let currentRowMeasurementSignatures = rowIdentifiers.map { rowID in
            waterfallMeasurementSignature(for: modelStore.resolvedRow(rowID)) ?? 0
        }
        // The legacy closure has no way to tell us that its measurement rules
        // changed. Reusing its geometry without an explicit caller-owned
        // version would be an unproven height cache hit.
        let measurementProofIsTrusted = waterfallMeasurementVersion > 0
            && currentRowMeasurementSignatures.allSatisfy { $0 != 0 }
        let key = PTCollectionWaterfallCacheKey(section: section,
                                                sectionIdentifier: sectionIdentifier ?? PTSectionIdentifier("section-\(section)"),
                                                width: width,
                                                version: version,
                                                layoutRevision: runtimeLayoutRevision,
                                                signature: waterfallConfigurationSignature(
                                                    width: width,
                                                    rowCount: effectiveRowCount,
                                                    itemOriginalX: effectiveItemOriginalX,
                                                    topContentSpace: effectiveTopContentSpace,
                                                    bottomContentSpace: effectiveBottomContentSpace,
                                                    itemSpace: effectiveItemSpace,
                                                    itemTrailingSpace: effectiveItemTrailingSpace),
                                                traitSignature: environment.trait,
                                                displayScale: environment.displayScale,
                                                layoutDirection: environment.layoutDirection,
                                                measurementStrategyVersion: waterfallMeasurementVersion)
        
        if measurementProofIsTrusted, let cache = waterfallCache.value(for: key) {
            let cacheMatches = cache.rowIdentifiers == rowIdentifiers
                && cache.rowContentRevisions == currentRowContentRevisions
                && cache.rowMeasurementSignatures == currentRowMeasurementSignatures
            if cacheMatches {
                return (cache.items, cache.contentHeight)
            }
        }
        
        let previous = measurementProofIsTrusted ? waterfallCache.entries()
            .filter { entry in
                entry.key.sectionIdentifier == key.sectionIdentifier
                    && entry.key.width == key.width
                    && entry.key.layoutRevision == key.layoutRevision
                    && entry.key.signature == key.signature
                    && entry.key.traitSignature == key.traitSignature
                    && entry.key.displayScale == key.displayScale
                    && entry.key.layoutDirection == key.layoutDirection
                    && entry.key.measurementStrategyVersion == key.measurementStrategyVersion
                    && entry.key.version <= key.version
                    && entry.value.rowIdentifiers.count < rowIdentifiers.count
                    && rowIdentifiers.starts(with: entry.value.rowIdentifiers)
            }
            .max { lhs, rhs in lhs.key.version < rhs.key.version } : nil

        let incremental: (frames: [CGRect], columnHeights: [CGFloat], contentHeight: CGFloat)? = previous.flatMap { entry in
            let cachedValue = entry.value
            guard waterfallPrefixMatches(cachedValue: cachedValue,
                                         rowIdentifiers: rowIdentifiers,
                                         rowContentRevisions: currentRowContentRevisions,
                                         rowMeasurementSignatures: currentRowMeasurementSignatures) else {
                return nil
            }
            return PTCollectionLayoutGeometry.waterfallIncremental(
                data: data,
                startIndex: cachedValue.rowIdentifiers.count,
                previousFrames: cachedValue.items.map(\.frame),
                previousColumnHeights: cachedValue.columnHeights,
                width: width,
                rowCount: effectiveRowCount,
                itemOriginalX: effectiveItemOriginalX,
                topContentSpace: effectiveTopContentSpace,
                bottomContentSpace: effectiveBottomContentSpace,
                itemSpace: effectiveItemSpace,
                itemTrailingSpace: effectiveItemTrailingSpace,
                itemHeight: itemHeight)
        }
        let result: (frames: [CGRect], columnHeights: [CGFloat], contentHeight: CGFloat)
        if let cachedResult = incremental {
            result = cachedResult
        } else {
            let full = PTCollectionLayoutGeometry.waterfall(data: data,
                                                            width: width,
                                                            rowCount: effectiveRowCount,
                                                            itemOriginalX: effectiveItemOriginalX,
                                                            topContentSpace: effectiveTopContentSpace,
                                                            bottomContentSpace: effectiveBottomContentSpace,
                                                            itemSpace: effectiveItemSpace,
                                                            itemTrailingSpace: effectiveItemTrailingSpace,
                                                            itemHeight: itemHeight)
            result = (frames: full.frames,
                      columnHeights: PTCollectionLayoutGeometry.waterfallColumnHeights(
                          frames: full.frames,
                          width: width,
                          rowCount: effectiveRowCount,
                          itemOriginalX: effectiveItemOriginalX,
                          topContentSpace: effectiveTopContentSpace,
                          itemSpace: effectiveItemSpace,
                          itemTrailingSpace: effectiveItemTrailingSpace),
                      contentHeight: full.contentHeight)
        }
        let items = result.frames.map { NSCollectionLayoutGroupCustomItem(frame: $0) }
        performanceDiagnostics.increment(.geometryItem, by: items.count)
        if measurementProofIsTrusted {
            waterfallCache.set(PTCollectionWaterfallCache(items: items,
                                                          contentHeight: result.contentHeight,
                                                          rowIdentifiers: rowIdentifiers,
                                                          columnHeights: result.columnHeights,
                                                          rowContentRevisions: currentRowContentRevisions,
                                                          rowMeasurementSignatures: currentRowMeasurementSignatures),
                               for: key)
        }
        return (items, result.contentHeight)
    }
    
    func clearWaterfallCache(section: Int, preservePrefix: Bool = false) {
        // 🌟 修复提升：原地过滤移除优化
        guard !preservePrefix else { return }
        waterfallCache.removeAll { $0.section == section }
    }

    private func waterfallConfigurationSignature(width: CGFloat,
                                                rowCount: Int,
                                                itemOriginalX: CGFloat,
                                                topContentSpace: CGFloat,
                                                bottomContentSpace: CGFloat,
                                                itemSpace: CGFloat,
                                                itemTrailingSpace: CGFloat) -> UInt64 {
        var hasher = Hasher()
        hasher.combine(PTCollectionLayoutGeometry.finite(width))
        hasher.combine(rowCount)
        hasher.combine(PTCollectionLayoutGeometry.finite(itemOriginalX))
        hasher.combine(PTCollectionLayoutGeometry.finite(topContentSpace))
        hasher.combine(PTCollectionLayoutGeometry.finite(bottomContentSpace))
        hasher.combine(PTCollectionLayoutGeometry.finite(itemSpace))
        hasher.combine(PTCollectionLayoutGeometry.finite(itemTrailingSpace))
        return UInt64(truncatingIfNeeded: hasher.finalize())
    }

    private func waterfallEnvironmentSignature() -> (trait: UInt64,
                                                      displayScale: CGFloat,
                                                      layoutDirection: Int) {
        let traits = collectionView.traitCollection
        var hasher = Hasher()
        hasher.combine(traits.preferredContentSizeCategory.rawValue)
        hasher.combine(traits.userInterfaceStyle.rawValue)
        hasher.combine(traits.accessibilityContrast.rawValue)
        hasher.combine(traits.horizontalSizeClass.rawValue)
        hasher.combine(traits.verticalSizeClass.rawValue)
        let direction = effectiveUserInterfaceLayoutDirection.rawValue
        hasher.combine(direction)
        let scale = max(1, collectionView.window?.screen.scale ?? traits.displayScale)
        return (UInt64(truncatingIfNeeded: hasher.finalize()), scale, direction)
    }

    private func waterfallMeasurementSignature(for row: PTRows?) -> UInt64? {
        guard let row, row.diffHash != 0 else { return nil }
        var hasher = Hasher()
        hasher.combine(row.reuseID)
        hasher.combine(row.nibName)
        hasher.combine(PTCollectionModelReceipt.cellClassSignature(for: row))
        hasher.combine(row.diffHash)
        let signature = UInt64(truncatingIfNeeded: hasher.finalize())
        return signature == 0 ? 1 : signature
    }

    private func waterfallPrefixMatches(cachedValue: PTCollectionWaterfallCache,
                                        rowIdentifiers: [PTRowIdentifier],
                                        rowContentRevisions: [UInt64],
                                        rowMeasurementSignatures: [UInt64]) -> Bool {
        let prefixCount = cachedValue.rowIdentifiers.count
        guard prefixCount > 0,
              prefixCount <= rowIdentifiers.count,
              cachedValue.items.count == prefixCount,
              cachedValue.rowContentRevisions.count == prefixCount,
              cachedValue.rowMeasurementSignatures.count == prefixCount,
              cachedValue.columnHeights.allSatisfy(\.isFinite),
              rowMeasurementSignatures.allSatisfy({ $0 != 0 }) else {
            return false
        }
        return Array(rowIdentifiers.prefix(prefixCount)) == cachedValue.rowIdentifiers
            && Array(rowContentRevisions.prefix(prefixCount)) == cachedValue.rowContentRevisions
            && Array(rowMeasurementSignatures.prefix(prefixCount)) == cachedValue.rowMeasurementSignatures
    }
}

//MARK: EmptyDataView
extension PTCollectionView {
    func setiOS17EmptyDataView() {
        reconcilePresentation()
    }

    // English: Recompute presentation from the latest committed snapshot and current intent.
    // Español: Recalcula la presentación usando el snapshot confirmado y la intención actual.
    // 中文：根据最新已提交 Snapshot 和当前意图重新计算展示状态。
    func reconcilePresentation() {
        guard diffableDataSource != nil else { return }
        if presentationCoordinator.skeletonRequested, !skeletonIsPending {
            collectionView.isSkeletonPresentationSuppressed = true
            PTUnavailableManager.hideUnavailableView(in: self)
            if isSkeletonVisible {
                bringSubviewToFront(skeletonOverlayView)
            }
            return
        }

        collectionView.isSkeletonPresentationSuppressed = false
        if explicitLoadingRequested {
            PTUnavailableManager.render(.loading, in: self)
            return
        }

        switch self.viewConfig.emptyShowType {
        case .Auto:
            self.showEmptyConfig()
        case .ThirtyParty:
            self.below17EmptyDataSet()
        case .System:
            self.showEmptyConfig()
        }
    }
    
    private func showEmptyConfig() {
        let snapshot = self.diffableDataSource.snapshot()
        let isEmpty = snapshot.numberOfItems == 0
        guard viewConfig.showEmptyAlert, isEmpty, let config = viewConfig.emptyViewConfig else {
            PTUnavailableManager.render(.content, in: self)
            return
        }

        PTUnavailableManager.render(.empty, in: self, config: config) { [weak self = self] in
            self?.showEmptyLoading()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                self?.emptyTap?(nil)
            }
        }
    }
    
    public func hideEmptyLoading(task: PTActionTask?) {
        if let token = emptyLoadingSkeletonToken {
            hideSkeleton(requestToken: token)
            emptyLoadingSkeletonToken = nil
        }
        explicitLoadingRequested = false
        PTUnavailableManager.hideUnavailableView(in: self, task: task)
        reconcilePresentation()
    }
    
    public func showEmptyLoading() {
        guard !presentationCoordinator.skeletonRequested else { return }
        explicitLoadingRequested = true
        if diffableDataSource.snapshot().numberOfItems == 0,
           let skeletonConfiguration = viewConfig.skeletonConfiguration {
            emptyLoadingSkeletonToken = beginSkeletonSession(configuration: skeletonConfiguration)
            return
        }
        PTUnavailableManager.render(.loading, in: self)
    }
    
    private func below17EmptyDataSet() {
        let snapshot = self.diffableDataSource.snapshot()
        let isEmpty = snapshot.numberOfItems == 0
        if self.viewConfig.showEmptyAlert {
            if isEmpty {
                if let empty = self.viewConfig.emptyViewConfig {
                    if let emptyCuston = empty.customerView {
                        collectionView.emptyDataSetView { view in
                            view.backgroundColor = empty.backgroundColor
                            view.customView(emptyCuston)
                                .verticalOffset(empty.verticalOffSet)
                                .isTouchAllowed(true)
                        }
                    } else {
                        let buttonAtt:PTRichText = """
                                    \(wrap: .embedding("""
                                    \(empty.buttonTitle,.font(empty.buttonFont),.paragraph(.alignment(.center),.lineSpacing(7.5)),.foreground(empty.buttonTextColor))
                                    """))
                                    """
                        
                        collectionView.emptyDataSetView { view in
                            view.backgroundColor = empty.backgroundColor
                            view.titleLabelString(empty.mainTitleAtt?.value)
                                .detailLabelString(empty.secondaryEmptyAtt?.value)
                                .image(empty.image)
                                .buttonTitle(buttonAtt.value, for: .normal)
                                .verticalOffset(empty.verticalOffSet)
                                .verticalSpace(empty.imageToTextPadding)
                                .didTapContentView {
                                    self.emptyTap?(view)
                                }
                                .didTapDataButton {
                                    self.emptyButtonTap?(view)
                                }
                        }
                    }
                    self.collectionView.reloadEmptyDataSet()
                }
            } else {
                self.reloadEmptyConfig()
            }
        } else {
            self.reloadEmptyConfig()
        }
    }
    
    public func reloadEmptyConfig() {
        guard !presentationCoordinator.skeletonRequested else { return }
        if self.viewConfig.showEmptyAlert {
            collectionView.reloadEmptyDataSet()
        }
    }
}

//MARK: Refresh
extension PTCollectionView {
    /// Creates a collection-owned refresh identity from the currently
    /// installed UIKit refresh controls. A stale token cannot complete a
    /// later pull/load-more cycle.
    @discardableResult
    @nonobjc public func beginRefreshTransaction() -> PTCollectionRefreshToken {
        _ = collectionView.pt.header?.beginRefreshTransaction()
        _ = collectionView.pt.footer?.beginRefreshTransaction()
        _ = collectionView.pt.trailer?.beginRefreshTransaction()
        _ = collectionView.pt.leftHeader?.beginRefreshTransaction()
        _ = collectionView.pt.autoFooter?.beginRefreshTransaction()
        adoptRefreshTransactionFromControls()
        if let currentRefreshTransaction { return currentRefreshTransaction }
        return makeRefreshTransactionToken()
    }

    /// Called immediately before a legacy header/footer callback is delivered,
    /// after the refresh component has already created its own PTRefreshToken.
    func adoptRefreshTransactionFromControls() {
        let headerToken = collectionView.pt.header?.currentRefreshToken
        let footerToken = collectionView.pt.footer?.currentRefreshToken
        let trailerToken = collectionView.pt.trailer?.currentRefreshToken
        let leftHeaderToken = collectionView.pt.leftHeader?.currentRefreshToken
        let autoFooterToken = collectionView.pt.autoFooter?.currentRefreshToken
        guard headerToken != nil || footerToken != nil || trailerToken != nil ||
                leftHeaderToken != nil || autoFooterToken != nil else { return }

        if let currentRefreshTransaction,
           currentRefreshTransaction.headerToken == headerToken,
           currentRefreshTransaction.footerToken == footerToken,
           currentRefreshTransaction.trailerToken == trailerToken,
           currentRefreshTransaction.leftHeaderToken == leftHeaderToken,
           currentRefreshTransaction.autoFooterToken == autoFooterToken {
            return
        }
        let _ = makeRefreshTransactionToken(headerToken: headerToken,
                                    footerToken: footerToken,
                                    trailerToken: trailerToken,
                                    leftHeaderToken: leftHeaderToken,
                                    autoFooterToken: autoFooterToken)
    }

    @discardableResult
    @nonobjc public func endRefresh(using token: PTCollectionRefreshToken) -> Bool {
        guard currentRefreshTransaction == token else { return false }
        if let headerToken = token.headerToken {
            collectionView.pt.header?.endRefreshing(using: headerToken)
        }
        if let footerToken = token.footerToken {
            collectionView.pt.footer?.endRefreshing(using: footerToken)
        }
        if let trailerToken = token.trailerToken {
            collectionView.pt.trailer?.endRefreshing(using: trailerToken)
        }
        if let leftHeaderToken = token.leftHeaderToken {
            collectionView.pt.leftHeader?.endRefreshing(using: leftHeaderToken)
        }
        if let autoFooterToken = token.autoFooterToken {
            collectionView.pt.autoFooter?.endRefreshing(using: autoFooterToken)
        }
        currentRefreshTransaction = nil
        return true
    }

    public func endRefresh() {
        // A token-aware load-more owner must release its own request. A
        // legacy endRefresh call is intentionally not allowed to close it.
        if activeSmartPrefetchToken != nil && !smartPrefetchRequestIsLegacy { return }
        if let currentRefreshTransaction {
            _ = endRefresh(using: currentRefreshTransaction)
            return
        }
        // The host's refresh completion is the explicit release for a failed
        // or retryable load-more request when no new page was committed.
        resetSmartPrefetchGate()
        self.collectionView.pt_endMJRefresh()
    }
    
    public func footerRefreshNoMore () {
        guard activeSmartPrefetchToken == nil || smartPrefetchRequestIsLegacy else { return }
        smartPrefetchNoMoreData = true
        resetSmartPrefetchGate()
        collectionView.pt.footer?.endRefreshingWithNoMoreData()
        collectionView.pt.autoFooter?.endRefreshingWithNoMoreData()
    }

    /// Token-aware no-more-data completion. It is a no-op for a stale page
    /// response and therefore cannot mark a newer footer cycle as exhausted.
    @nonobjc public func footerRefreshNoMore(using token: PTCollectionLoadMoreToken) {
        guard finishSmartPrefetch(token, noMoreData: true) else { return }
        collectionView.pt.footer?.endRefreshingWithNoMoreData()
        collectionView.pt.autoFooter?.endRefreshingWithNoMoreData()
    }
    
    public func footerRefreshReset() {
        smartPrefetchNoMoreData = false
        advanceSmartPrefetchGeneration(resetNoMoreData: true)
        currentRefreshTransaction = nil
        collectionView.pt.footer?.resetNoMoreData()
        collectionView.pt.autoFooter?.resetNoMoreData()
    }

    private func makeRefreshTransactionToken(headerToken: PTRefreshToken? = nil,
                                              footerToken: PTRefreshToken? = nil,
                                              trailerToken: PTRefreshToken? = nil,
                                              leftHeaderToken: PTRefreshToken? = nil,
                                              autoFooterToken: PTRefreshToken? = nil) -> PTCollectionRefreshToken {
        refreshTransactionGeneration &+= 1
        if refreshTransactionGeneration == 0 { refreshTransactionGeneration = 1 }
        let token = PTCollectionRefreshToken(generation: refreshTransactionGeneration,
                                             modelRevision: modelStore.revision,
                                             headerToken: headerToken,
                                             footerToken: footerToken,
                                             trailerToken: trailerToken,
                                             leftHeaderToken: leftHeaderToken,
                                             autoFooterToken: autoFooterToken)
        currentRefreshTransaction = token
        return token
    }
}

//MARK: Register
extension PTCollectionView {
    public func registerHeaderIdsNClasss(ids:[String],viewClass:AnyClass,kind:String) {
        collectionView.registerSupplementaryView(ids: ids, viewClass: viewClass, kind: kind)
    }
    
    public func registerClassCells(classs:[String:AnyClass]) {
        collectionView.registerClassCells(classs: classs)
    }
    
    public func registerNibCells(nib:[String:String]) {
        collectionView.registerNibCells(nib: nib)
    }
    
    public func registerSupplementaryView(classs:[String:AnyClass],kind:String) {
        collectionView.registerSupplementaryView(classs: classs, kind: kind)
    }
}

extension PTCollectionView {
    public func reloadSections(at indexes: [Int],
                               animated: Bool = true,
                               completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "reloadSections",
                                  sections: indexes,
                                  cancellationCompletion: { @MainActor in completion?() }) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }

            var seenIndexes = Set<Int>()
            let sectionIdentifiers = self.modelStore.sectionIdentifiers()

            let validIndexes = indexes.filter { index in
                index >= 0 &&
                index < sectionIdentifiers.count &&
                seenIndexes.insert(index).inserted
            }

            let validSections = validIndexes.map {
                sectionIdentifiers[$0]
            }

            guard !validSections.isEmpty else {
                completion?()
                finish()
                return
            }

            for index in validIndexes {
                if self.viewConfig.viewType == .WaterFall,
                   self.waterFallLayout != nil {
                    self.clearWaterfallCache(section: index)
                }

                self.markSectionDirty(index)
            }

            self.applySnapshot(
                self.diffableDataSource.snapshot(),
                animatingDifferences: animated && self.structureAnimationEnabled,
                intent: PTCollectionSnapshotApplyIntent(reloadSectionIDs: Set(validSections))
            ) {
                completion?()
                finish()
            }
        }
    }
    
    public func reloadRows(_ rows: [PTRows],
                           in section: Int,
                           completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "reloadRows",
                                  kind: .content,
                                  cancellationCompletion: { @MainActor in completion?() }) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }

            let sectionIDs = self.modelStore.sectionIdentifiers()
            guard section >= 0, section < sectionIDs.count else {
                self.reportUpdateError(.invalidSectionIndex(section))
                completion?()
                finish()
                return
            }
            let sectionID = sectionIDs[section]
            let rowIDs = rows.map { PTRowIdentifier($0.diffId) }
            guard !rowIDs.isEmpty,
                  Set(rowIDs).count == rowIDs.count,
                  rowIDs.allSatisfy({ self.modelStore.rowLocation(for: $0)?.section == sectionID }),
                  self.modelStore.update(rows: rows) else {
                self.reportUpdateError(.duplicateRowIdentifier("reloadRows"))
                completion?()
                finish()
                return
            }
            self.performContentRefresh(sectionIDs: [sectionID],
                                       rowIDs: Set(rowIDs),
                                       invalidateLayout: true,
                                       finish: {
                completion?()
                finish()
            })
        }
    }
    
    public func reloadSectionsRows(_ rowsMap: [Int: [PTRows]],
                                   completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "reloadSectionRows",
                                  kind: .content,
                                  sections: Array(rowsMap.keys),
                                  cancellationCompletion: completion) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }

            let sectionIDs = self.modelStore.sectionIdentifiers()
            var admittedSectionIDs = Set<PTSectionIdentifier>()
            var allRows: [PTRows] = []
            var seenRows = Set<PTRowIdentifier>()
            for (sectionIndex, rows) in rowsMap {
                guard sectionIndex >= 0, sectionIndex < sectionIDs.count else {
                    self.reportUpdateError(.invalidSectionIndex(sectionIndex))
                    completion?()
                    finish()
                    return
                }
                let sectionID = sectionIDs[sectionIndex]
                admittedSectionIDs.insert(sectionID)
                for row in rows {
                    let rowID = PTRowIdentifier(row.diffId)
                    guard seenRows.insert(rowID).inserted,
                          self.modelStore.rowLocation(for: rowID)?.section == sectionID else {
                        self.reportUpdateError(.duplicateRowIdentifier("reloadSectionRows"))
                        completion?()
                        finish()
                        return
                    }
                    allRows.append(row)
                }
            }
            guard !allRows.isEmpty, self.modelStore.update(rows: allRows) else {
                self.reportUpdateError(.duplicateRowIdentifier("reloadSectionRows"))
                completion?()
                finish()
                return
            }
            self.performContentRefresh(sectionIDs: admittedSectionIDs,
                                       rowIDs: seenRows,
                                       invalidateLayout: true,
                                       finish: {
                completion?()
                finish()
            })
        }
    }
    
    public func reloadAllData(animated: Bool = true,
                              completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "reloadAllData") { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }

            // Section-local invalidation is keyed by the bumped layout
            // revision; unrelated sections keep their warm geometry entries.
            self.waterfallCache.removeAll()
            self.fallbackLayouts.removeAll()

            let snapshot = self.diffableDataSource.snapshot()

            let allSections =
                snapshot.sectionIdentifiers

            guard !allSections.isEmpty else {
                completion?()
                finish()
                return
            }

            for section in allSections {
                self.resolvedSection(section).layoutVersion += 1
            }

            let allExistingItems =
                snapshot.itemIdentifiers

            self.applySnapshot(
                snapshot,
                animatingDifferences: animated && self.structureAnimationEnabled,
                intent: PTCollectionSnapshotApplyIntent(
                    reloadPhysicalRowIDs: Set(allExistingItems),
                    reloadSectionIDs: Set(allSections)
                )
            ) { [weak self] in

                guard let self else {
                    completion?()
                    finish()
                    return
                }

                if self.viewConfig.viewType == .WaterFall,
                   self.waterFallLayout != nil {
                    self.collectionView
                        .collectionViewLayout
                        .invalidateLayout()
                }

                completion?()
                finish()
            }
        }
    }
    
    public func softReloadAllData(animated: Bool = false,
                                  completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "softReloadAllData", kind: .content) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }

            let snapshot = self.diffableDataSource.snapshot()

            let allItems =
                snapshot.itemIdentifiers

            self.cellConfigurationDiagnostics.request(allItems)

            guard !allItems.isEmpty else {
                completion?()
                finish()
                return
            }

            self.applySnapshot(
                snapshot,
                animatingDifferences: animated && self.contentAnimationEnabled,
                invalidatesOrthogonalGeometry: false,
                intent: PTCollectionSnapshotApplyIntent(
                    reconfigurePhysicalRowIDs: Set(allItems)
                )
            ) {
                completion?()
                finish()
            }
        }
    }

    // English: Reload only the cells whose models changed while keeping Diffable structure intact.
    // Español: Recarga solo las celdas cuyos modelos cambiaron y conserva intacta la estructura Diffable.
    // 中文：只刷新模型发生变化的 Cell，不改变 Diffable 结构。
    public func reloadItemContent(at indexPaths: [IndexPath], completion: PTActionTask? = nil) {
        enqueueContentRefresh(name: "reloadItemContent",
                              sections: [],
                              indexPaths: indexPaths,
                              invalidateLayout: false,
                              completion: completion)
    }

    // English: Reload every item in selected sections without rebuilding their identities.
    // Español: Recarga todos los elementos de las secciones seleccionadas sin reconstruir sus identidades.
    // 中文：刷新指定 Section 的全部内容，但不重建身份和结构。
    public func reloadSectionContent(at indexes: [Int],
                                     invalidateLayout: Bool = false,
                                     completion: PTActionTask? = nil) {
        enqueueContentRefresh(name: "reloadSectionContent",
                              sections: indexes,
                              indexPaths: [],
                              invalidateLayout: invalidateLayout,
                              completion: completion)
    }

    // English: Reconfigure lightweight content using the native Diffable path.
    // Español: Reconfigura contenido ligero usando la ruta Diffable nativa.
    // 中文：使用系统 Diffable 路径重新配置轻量内容。
    public func reconfigureSections(at indexes: [Int], completion: PTActionTask? = nil) {
        enqueueContentRefresh(name: "reconfigureSections",
                              sections: indexes,
                              indexPaths: [],
                              invalidateLayout: false,
                              completion: completion)
    }

    // English: Replace selected cells explicitly when the cell class or reuse path changed.
    // Español: Reemplaza explícitamente las celdas seleccionadas cuando cambió su clase o ruta de reuse.
    // 中文：当 Cell 类型或复用路径变化时，显式替换指定 Cell。
    public func reloadItemCell(at indexPaths: [IndexPath], completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "reloadItemCell",
                                 kind: .structure,
                                 items: indexPaths) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }
            let snapshot = self.diffableDataSource.snapshot()
            let logicalIDs = Set(self.logicalRowIdentifiers(for: Set(indexPaths), in: snapshot))
            guard !logicalIDs.isEmpty else {
                completion?()
                finish()
                return
            }
            let rowIDs = Set(logicalIDs.flatMap { self.presentationAdapter.physicalIDs(for: $0) })
            self.applySnapshot(snapshot,
                               animatingDifferences: self.structureAnimationEnabled,
                               intent: PTCollectionSnapshotApplyIntent(
                                reloadPhysicalRowIDs: rowIDs
                               )) {
                completion?()
                finish()
            }
        }
    }

    // English: Replace all cells in selected sections without rebuilding section identities.
    // Español: Reemplaza todas las celdas de las secciones seleccionadas sin reconstruir sus identidades.
    // 中文：替换指定 Section 中的所有 Cell，不重建 Section 身份。
    public func reloadSectionCells(at indexes: [Int], completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "reloadSectionCells",
                                 kind: .structure,
                                 sections: indexes) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }
            let sectionIdentifiers = self.modelStore.sectionIdentifiers()
            let logicalIDs: Set<PTRowIdentifier> = Set(indexes.flatMap { index -> [PTRowIdentifier] in
                guard sectionIdentifiers.indices.contains(index) else { return [] }
                return self.modelStore.rowIdentifiers(in: sectionIdentifiers[index])
            })
            let rowIDs = Set(logicalIDs.flatMap { self.presentationAdapter.physicalIDs(for: $0) })
            guard !rowIDs.isEmpty else {
                completion?()
                finish()
                return
            }
            let snapshot = self.diffableDataSource.snapshot()
            self.applySnapshot(snapshot,
                               animatingDifferences: self.structureAnimationEnabled,
                               intent: PTCollectionSnapshotApplyIntent(
                                reloadPhysicalRowIDs: rowIDs
                               )) {
                completion?()
                finish()
            }
        }
    }

    // English: Admit the model mutation and content refresh as one queued transaction.
    // Español: Admite la mutación del modelo y el refresco como una sola transacción.
    // 中文：将 ModelStore 变更和内容刷新作为一个队列事务入场。
    public func updateRow(_ row: PTRows, completion: PTActionTask? = nil) {
        enqueueContentRefreshByID(name: "updateRow",
                                  sectionIDs: [],
                                  rowIDs: [PTRowIdentifier(row.diffId)],
                                  invalidateLayout: false,
                                  modelUpdate: { [weak self] in
            self?.modelStore.update(row: row)
        },
                                  completion: completion)
    }

    public func updateRows(_ rows: [PTRows],
                           reload: Bool = true,
                           completion: PTActionTask? = nil) {
        guard reload else {
            updateCoordinator.enqueue(name: "updateRows", kind: .content) { [weak self] finish in
                self?.modelStore.update(rows: rows)
                completion?()
                finish()
            }
            return
        }
        enqueueContentRefreshByID(name: "updateRows",
                                  sectionIDs: [],
                                  rowIDs: Set(rows.map { PTRowIdentifier($0.diffId) }),
                                  invalidateLayout: false,
                                  modelUpdate: { [weak self] in
            self?.modelStore.update(rows: rows)
        },
                                  completion: completion)
    }

    public func updateItemContent(at indexPath: IndexPath,
                                  using row: PTRows,
                                  invalidateLayout: Bool = false,
                                  completion: PTActionTask? = nil) {
        let snapshot = diffableDataSource.snapshot()
        guard let physicalID = dataCoordinator.rowIdentifier(at: indexPath, in: snapshot),
              logicalRowIdentifier(for: physicalID) == PTRowIdentifier(row.diffId) else {
            completion?()
            return
        }
        enqueueContentRefreshByID(name: "updateItemContent",
                                  sectionIDs: [],
                                  rowIDs: [PTRowIdentifier(row.diffId)],
                                  invalidateLayout: invalidateLayout,
                                  modelUpdate: { [weak self] in
            self?.modelStore.update(row: row)
        },
                                  completion: completion)
    }

    private func reloadItemContent(at indexPaths: [IndexPath],
                                   modelUpdate: PTCollectionUpdateCoordinator.ModelMutation?,
                                   completion: PTActionTask?) {
        enqueueContentRefresh(name: "reloadItemContent",
                              sections: [],
                              indexPaths: indexPaths,
                              invalidateLayout: false,
                              modelUpdate: modelUpdate,
                              completion: completion)
    }

    private func enqueueContentRefresh(name: String,
                                       sections: [Int],
                                       indexPaths: [IndexPath],
                                       invalidateLayout: Bool,
                                       modelUpdate: PTCollectionUpdateCoordinator.ModelMutation? = nil,
                                       completion: PTActionTask?) {
        let admissionSnapshot = diffableDataSource.snapshot()
        let admittedSectionIDs = Set(sections.compactMap { section in
            admissionSnapshot.sectionIdentifiers.indices.contains(section)
                ? admissionSnapshot.sectionIdentifiers[section]
                : nil
        })
        let admittedRowIDs = Set(logicalRowIdentifiers(for: Set(indexPaths), in: admissionSnapshot))
        enqueueContentRefreshByID(name: name,
                                  sectionIDs: admittedSectionIDs,
                                  rowIDs: admittedRowIDs,
                                  invalidateLayout: invalidateLayout,
                                  modelUpdate: modelUpdate,
                                  completion: completion)
    }

    private func enqueueContentRefreshByID(name: String,
                                           sectionIDs: Set<PTSectionIdentifier>,
                                           rowIDs: Set<PTRowIdentifier>,
                                           invalidateLayout: Bool,
                                           modelUpdate: PTCollectionUpdateCoordinator.ModelMutation? = nil,
                                           completion: PTActionTask?) {
        let completionHandler: PTCollectionUpdateCoordinator.Completion?
        if let completion {
            completionHandler = { @MainActor in completion() }
        } else {
            completionHandler = nil
        }
        updateCoordinator.enqueueContentByID(name: name,
                                             sectionIDs: sectionIDs,
                                             rowIDs: rowIDs,
                                             invalidateLayout: invalidateLayout,
                                             modelUpdate: modelUpdate,
                                             body: { [weak self] sectionIDs, rowIDs, invalidatesLayout, finish in
            guard let self else {
                finish()
                return
            }
            self.performContentRefresh(sectionIDs: sectionIDs,
                                       rowIDs: rowIDs,
                                       invalidateLayout: invalidatesLayout,
                                       finish: finish)
        },
                                         completion: completionHandler)
    }

    // English: Reconfigure visible cells for theme, language and presentation-only changes.
    // Español: Reconfigura las celdas visibles para cambios de tema, idioma y presentación.
    // 中文：用于主题、语言等展示变化，只重新配置当前可见 Cell。
    public func reloadVisibleContent(completion: PTActionTask? = nil) {
        reloadItemContent(at: collectionView.indexPathsForVisibleItems, completion: completion)
    }

    // English: Invalidate section geometry after direct header, footer, or layout-configuration mutation.
    // Español: Invalida la geometría tras mutar directamente el header, footer o la configuración de layout.
    // 中文：直接修改 Header、Footer 或布局配置后，调用此方法使 Section 几何失效。
    public func invalidateSectionLayout(at indexes: [Int], completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "invalidateSectionLayout",
                                  kind: .layout,
                                  sections: indexes) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }
            let snapshot = self.diffableDataSource.snapshot()
            for index in indexes where snapshot.sectionIdentifiers.indices.contains(index) {
                self.clearWaterfallCache(section: index)
                self.markSectionDirty(index)
            }
            self.collectionView.collectionViewLayout.invalidateLayout()
            completion?()
            finish()
        }
    }

    // English: Invalidate only the geometry cache for the requested rows.
    // Español: Invalida solo la caché geométrica de las filas solicitadas.
    // 中文：只清理指定 Row 的几何缓存。
    public func invalidateItemLayout(at indexPaths: [IndexPath], completion: PTActionTask? = nil) {
        updateCoordinator.enqueue(name: "invalidateItemLayout",
                                  kind: .layout,
                                  items: indexPaths) { [weak self] finish in
            guard let self else {
                completion?()
                finish()
                return
            }
            var sections = Set<Int>()
            for indexPath in indexPaths {
                guard self.diffableDataSource.itemIdentifier(for: indexPath) != nil else { continue }
                self.heightCache.removeAll()
                sections.insert(indexPath.section)
            }
            for section in sections {
                self.clearWaterfallCache(section: section)
                self.markSectionDirty(section)
            }
            self.collectionView.collectionViewLayout.invalidateLayout()
            completion?()
            finish()
        }
    }
}

//MARK: Get Models (Data Query)
extension PTCollectionView {
    
    public func getRow(at indexPath: IndexPath) -> PTRows? {
        guard let row = diffableDataSource.itemIdentifier(for: indexPath) else { return nil }
        return resolvedRow(row)
    }
    
    public func getRows(at indexPaths: [IndexPath]) -> [PTRows] {
        return indexPaths.compactMap { getRow(at: $0) }
    }
    
    public func getRow(by diffId: String) -> PTRows? {
        let snapshot = diffableDataSource.snapshot()
        guard let row = snapshot.itemIdentifiers.first(where: { $0.diffId == diffId }) else { return nil }
        return resolvedRow(row)
    }
    
    public func getAllRows(in section: Int) -> [PTRows] {
        let snapshot = diffableDataSource.snapshot()
        let sectionIdentifiers = snapshot.sectionIdentifiers
        guard section >= 0 && section < sectionIdentifiers.count else { return [] }
        let targetSection = sectionIdentifiers[section]
        return snapshot.itemIdentifiers(inSection: targetSection).map(resolvedRow)
    }
    
    public func getSectionRowsMap(from indexPaths: [IndexPath]) -> [Int: [PTRows]] {
        var rowsMap: [Int: [PTRows]] = [:]
        for indexPath in indexPaths {
            if let row = self.getRow(at: indexPath) {
                rowsMap[indexPath.section, default: []].append(row)
            }
        }
        return rowsMap
    }
    
    public func getSectionIndex(byHeaderID headerID: String) -> Int? {
        let snapshot = self.diffableDataSource.snapshot()
        let index = snapshot.sectionIdentifiers.firstIndex { sectionModel in
            return resolvedSection(sectionModel).headerReuseID == headerID
        }
        return index
    }
}
