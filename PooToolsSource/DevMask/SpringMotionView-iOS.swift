//
//  SpringMotionView-iOS.swift
//  
//
//  Created by Anton Barkov on 29.03.2023.
//

#if canImport(UIKit)

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

@MainActor
private final class SpringMotionDisplayLinkProxy: NSObject {
    weak var owner: SpringMotionView?

    @objc func tick() {
        owner?.updatePosition()
    }
}

open class SpringMotionView: UIView {
    
    /// Configuration that adjusts the spring physics behind the animation.
    public var configuration: SpringConfiguration = .default {
        didSet {
            motionPhysics = .init(configuration: configuration, timeStep: timeStep)
        }
    }
    
    /// A closure that is called on every step of animation.
    /// Within it you should update any relevant constraints to position the view according
    /// to the `CGPoint` parameter passed into the closure. This point represents the center of the view.
    public var onPositionUpdate: ((CGPoint) -> Void)?
    
    /// Moves the view to the specified point with spring animation.
    ///
    /// - Parameter point: a `CGPoint` that defines the view's destination and represents the view's center point.
    public func move(to point: CGPoint) {
        destinationPoint = point
    }

    // MARK: Private
    private var destinationPoint: CGPoint? {
        didSet {
            startMotion()
        }
    }

    private lazy var motionPhysics = SpringMotionPhysics(configuration: configuration, timeStep: timeStep)
    private let timeStep: Float = 0.008
    private var currentMotionState: SpringMotionState?
    private var displayLink: CADisplayLink?
    private var motionTimeStep: Float = 1.0 / 60.0
    private lazy var displayLinkProxy: SpringMotionDisplayLinkProxy = {
        let proxy = SpringMotionDisplayLinkProxy()
        proxy.owner = self
        return proxy
    }()
    private var anchorWindowFrameObservation: NSKeyValueObservation?

    public convenience init() {
        self.init(frame: .zero)
    }

    override public init(frame: CGRect) {
        super.init(frame: frame)
        installLifecycleObservers()
    }

    required public init?(coder: NSCoder) {
        super.init(coder: coder)
        installLifecycleObservers()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - Start/stop motion
private extension SpringMotionView {

    func startMotion() {
        guard displayLink == nil else { return }
        displayLink = CADisplayLink(target: displayLinkProxy,
                                    selector: #selector(SpringMotionDisplayLinkProxy.tick))
        displayLink?.add(to: .main, forMode: .common)
    }
    
    @objc func updatePosition() {
        guard let destinationPoint else {
            stopMotion()
            return
        }
        
        let frameInterval = displayLink?.duration ?? (1.0 / 60.0)
        let safeInterval = frameInterval.isFinite ? max(1.0 / 240.0, min(1.0 / 15.0, frameInterval)) : 1.0 / 60.0
        if abs(Float(safeInterval) - motionTimeStep) > 0.0005 {
            motionTimeStep = Float(safeInterval)
            motionPhysics = .init(configuration: configuration, timeStep: motionTimeStep)
        }
        let currentState = currentMotionState ?? .init(position: frame.center, velocity: .zero)
        let nextState = motionPhysics.calculateNextState(from: currentState, destinationPoint: destinationPoint)
        
        if abs(nextState.velocity.horizontal) < 0.01 && abs(nextState.velocity.vertical) < 0.01 {
            stopMotion()
            return
        }
        
        onPositionUpdate?(nextState.position)
        currentMotionState = nextState
    }

    func stopMotion() {
        displayLink?.invalidate()
        displayLink = nil
        currentMotionState = nil
    }

    func installLifecycleObservers() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleBackground),
                                               name: UIApplication.didEnterBackgroundNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleForeground),
                                               name: UIApplication.willEnterForegroundNotification,
                                               object: nil)
    }

    @objc func handleBackground() {
        stopMotion()
    }

    @objc func handleForeground() {
        if destinationPoint != nil, window != nil {
            startMotion()
        }
    }
}

extension SpringMotionView {
    public override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil { stopMotion() }
        super.willMove(toWindow: newWindow)
    }
}

#endif
