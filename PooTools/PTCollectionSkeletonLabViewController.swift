//
//  PTCollectionSkeletonLabViewController.swift
//  PooTools_Example
//
// English: Demonstrate the unified PTCollectionView skeleton without changing Diffable content.
// Español: Demuestra el skeleton unificado de PTCollectionView sin cambiar el contenido Diffable.
// 中文：演示统一的 PTCollectionView 骨架，同时不改变 Diffable 内容。
//

import UIKit
import SnapKit
import ptools
import PooTools

@MainActor
private final class PTCollectionSkeletonDemoCell: UICollectionViewCell {
    static let reuseIdentifier = "PTCollectionSkeletonDemoCell"

    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.font = .preferredFont(forTextStyle: .body)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        contentView.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12))
        }
        contentView.backgroundColor = .secondarySystemBackground
        contentView.layer.cornerRadius = 10
        contentView.layer.masksToBounds = true
    }

    required init?(coder: NSCoder) { nil }

    func render(row: PTRows) {
        titleLabel.text = row.title
        accessibilityLabel = row.title
    }
}

@MainActor
final class PTCollectionSkeletonLabViewController: PTBaseViewController {
    private let skeletonStyleControl = UISegmentedControl(items: ["Shimmer", "Pulse", "Solid", "None"])
    private let contentControl = UISegmentedControl(items: ["Block", "Card", "Avatar"])
    private let scenarioControl = UISegmentedControl(items: ["First frame", "Staged", "Cache", "Empty/Fail/Cancel", "Race"])
    private let stateLabel = UILabel()
    private let diagnosticsLabel = UILabel()
    private let showButton = UIButton(type: .system)
    private let hideButton = UIButton(type: .system)
    private let refreshButton = UIButton(type: .system)
    private let list: PTCollectionView
    private var activeRequestToken: PTCollectionSkeletonRequestToken?
    private var scenarioTask: Task<Void, Never>?

    init() {
        let config = PTCollectionViewConfig()
        config.viewType = .Normal
        config.itemHeight = 64
        config.cellLeadingSpace = 12
        config.cellTrailingSpace = 12
        config.contentTopSpace = 12
        config.contentBottomSpace = 12
        config.skeletonItemCount = 6
        config.skeletonCornerRadius = 10
        list = PTCollectionView(viewConfig: config)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "Collection Skeleton Lab"
        view.backgroundColor = .systemBackground
        configureControls()
        reloadContent()
    }

    private func configureControls() {
        skeletonStyleControl.selectedSegmentIndex = 0
        contentControl.selectedSegmentIndex = 1
        scenarioControl.selectedSegmentIndex = 0
        skeletonStyleControl.addTarget(self, action: #selector(configurationChanged), for: .valueChanged)
        contentControl.addTarget(self, action: #selector(configurationChanged), for: .valueChanged)
        scenarioControl.addTarget(self, action: #selector(configurationChanged), for: .valueChanged)

        showButton.setTitle("Show", for: .normal)
        hideButton.setTitle("Hide", for: .normal)
        refreshButton.setTitle("Refresh Content", for: .normal)
        showButton.addTarget(self, action: #selector(showSkeleton), for: .touchUpInside)
        hideButton.addTarget(self, action: #selector(hideSkeleton), for: .touchUpInside)
        refreshButton.addTarget(self, action: #selector(refreshContent), for: .touchUpInside)

        stateLabel.font = .preferredFont(forTextStyle: .caption1)
        stateLabel.textColor = .secondaryLabel
        stateLabel.text = "Content"
        diagnosticsLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        diagnosticsLabel.textColor = .tertiaryLabel
        diagnosticsLabel.numberOfLines = 0
        diagnosticsLabel.adjustsFontForContentSizeCategory = true

        let controls = UIStackView(arrangedSubviews: [
            skeletonStyleControl,
            contentControl,
            scenarioControl,
            showButton,
            hideButton,
            refreshButton,
            stateLabel,
            diagnosticsLabel
        ])
        controls.axis = .vertical
        controls.spacing = 8
        view.addSubview(controls)
        controls.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(PTAppBaseConfig.share.defaultViewSpace)
            make.top.equalToSuperview().inset(CGFloat.kNavBarHeight_Total + 12)
        }
        
        list.registerClassCells(classs: [PTCollectionSkeletonDemoCell.reuseIdentifier: PTCollectionSkeletonDemoCell.self])
        list.cellInCollectionV2 = { collectionView, context in
            collectionView.dequeueReusableCell(withReuseIdentifier: PTCollectionSkeletonDemoCell.reuseIdentifier,
                                                for: context.indexPath)
        }
        list.configureCell = { _, cell, context in
            (cell as? PTCollectionSkeletonDemoCell)?.render(row: context.row)
        }
        view.addSubview(list)
        list.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
            make.top.equalTo(controls.snp.bottom)
        }
        updateDiagnostics()
    }

    private func reloadContent() {
        let rows = (0..<8).map { index in
            PTRows(title: "Content row \(index + 1)",
                   ID: PTCollectionSkeletonDemoCell.reuseIdentifier,
                   diffId: "skeleton-demo-\(index)")
        }
        list.showCollectionDetail(collectionData: [PTSection(identifier: "skeleton-demo", rows: rows)], animated: false)
        stateLabel.text = "Content: \(rows.count) rows"
        updateDiagnostics()
    }

    private var selectedAnimation: PTCollectionSkeletonAnimationStyle {
        switch skeletonStyleControl.selectedSegmentIndex {
        case 1: return .pulse
        case 2: return .solid
        case 3: return .none
        default: return .shimmer
        }
    }

    private var selectedContent: PTCollectionSkeletonContent {
        switch contentControl.selectedSegmentIndex {
        case 1: return .card
        case 2: return .avatarText
        default: return .block
        }
    }

    private var skeletonConfiguration: PTCollectionSkeletonConfiguration {
        PTCollectionSkeletonConfiguration(
            layout: PTCollectionSkeletonLayout(itemHeight: 64,
                                                verticalSpacing: 12,
                                                cornerRadius: 10),
            appearance: PTCollectionSkeletonAppearance(),
            animation: PTCollectionSkeletonAnimation(style: selectedAnimation),
            transition: .crossDissolve(duration: 0.2),
            content: selectedContent,
            itemCountMode: .fillViewport(extraRows: 1),
            interactionPolicy: .blocksTouches,
            minimumVisibleDuration: 0.35,
            accessibilityLabel: "内容加载中")
    }

    @objc private func configurationChanged() {
        guard list.isSkeletonVisible else { return }
        list.updateSkeleton(configuration: skeletonConfiguration)
    }

    @objc private func showSkeleton() {
        activeRequestToken = list.beginSkeletonSession(configuration: skeletonConfiguration)
        stateLabel.text = "Skeleton: \(list.skeletonDiagnostics.itemCount) items"
        updateDiagnostics()
    }

    @objc private func hideSkeleton() {
        if let activeRequestToken {
            list.hideSkeleton(requestToken: activeRequestToken)
        } else {
            list.hideSkeleton()
        }
        stateLabel.text = "Content"
        updateDiagnostics()
    }

    @objc private func refreshContent() {
        scenarioTask?.cancel()
        switch scenarioControl.selectedSegmentIndex {
        case 1:
            runStagedScenario()
        case 2:
            runCacheScenario()
        case 3:
            runEmptyCancellationScenario()
        case 4:
            runRaceScenario()
        default:
            runFirstFrameScenario()
        }
    }

    private func rows(count: Int, prefix: String) -> [PTRows] {
        (0..<count).map { index in
            PTRows(title: "Fixture row \(index + 1)",
                   ID: PTCollectionSkeletonDemoCell.reuseIdentifier,
                   diffId: "\(prefix)-\(index)")
        }
    }

    private func runFirstFrameScenario() {
        list.clearAllData()
        activeRequestToken = list.beginSkeletonSession(configuration: skeletonConfiguration)
        stateLabel.text = "First frame: waiting for real snapshot"
        scenarioTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard let self, !Task.isCancelled else { return }
            let section = PTSection(identifier: "first-frame", rows: self.rows(count: 6, prefix: "first"))
            self.list.showCollectionDetail(collectionData: [section], animated: false)
            self.stateLabel.text = "First frame: committed"
            self.updateDiagnostics()
        }
        updateDiagnostics()
    }

    private func runStagedScenario() {
        list.clearAllData()
        activeRequestToken = list.beginSkeletonSession(configuration: skeletonConfiguration)
        stateLabel.text = "Staged: empty frame → real content"
        scenarioTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            guard let self, !Task.isCancelled else { return }
            // This is a real empty snapshot; it must not dismiss the skeleton.
            self.list.showCollectionDetail(collectionData: [PTSection(identifier: "staged", rows: [])], animated: false)
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            self.list.showCollectionDetail(collectionData: [PTSection(identifier: "staged", rows: self.rows(count: 5, prefix: "staged"))], animated: false)
            self.stateLabel.text = "Staged: enrichment committed"
            self.updateDiagnostics()
        }
        updateDiagnostics()
    }

    private func runCacheScenario() {
        scenarioTask?.cancel()
        let cached = PTSection(identifier: "cached", rows: rows(count: 4, prefix: "cached"))
        list.showCollectionDetail(collectionData: [cached], animated: false)
        activeRequestToken = nil
        stateLabel.text = "Cache retained: no skeleton for valid content"
        updateDiagnostics()
    }

    private func runEmptyCancellationScenario() {
        list.clearAllData()
        activeRequestToken = list.beginSkeletonSession(configuration: PTCollectionSkeletonConfiguration(
            showDelay: 0.15,
            minimumVisibleDuration: 0.2,
            accessibilityLabel: "Fixture loading"))
        stateLabel.text = "Empty/failure/cancel: request cancelled before delay"
        let token = activeRequestToken
        scenarioTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            guard let self, !Task.isCancelled else { return }
            if let token { self.list.hideSkeleton(requestToken: token) }
            self.updateDiagnostics()
        }
        updateDiagnostics()
    }

    private func runRaceScenario() {
        list.clearAllData()
        let first = list.beginSkeletonSession(configuration: PTCollectionSkeletonConfiguration(showDelay: 0.18,
                                                                                               accessibilityLabel: "First generation"))
        activeRequestToken = list.beginSkeletonSession(configuration: skeletonConfiguration)
        let second = activeRequestToken
        stateLabel.text = "Race: old token cannot hide new session"
        list.hideSkeleton(requestToken: first)
        scenarioTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(140))
            guard let self, !Task.isCancelled else { return }
            self.list.showCollectionDetail(collectionData: [PTSection(identifier: "race", rows: self.rows(count: 3, prefix: "race"))], animated: false)
            if let second {
                _ = self.list.commitSkeleton(requestToken: second)
            }
            self.updateDiagnostics()
        }
        updateDiagnostics()
    }

    private func updateDiagnostics() {
        let diagnostics = list.skeletonDiagnostics
        let token = diagnostics.requestToken.map { String($0.rawValue) } ?? "-"
        let committed = diagnostics.committedToken.map { String($0.rawValue) } ?? "-"
        diagnosticsLabel.text = "token: \(token)  committed: \(committed)\n" +
            "real snapshot: \(diagnostics.realSnapshotSectionCount)s/\(diagnostics.realSnapshotItemCount)i  " +
            "applies: \(diagnostics.realSnapshotApplyCount)  activity: \(diagnostics.animationActivityCount)/\(diagnostics.animationActivityBudget)"
    }

}
