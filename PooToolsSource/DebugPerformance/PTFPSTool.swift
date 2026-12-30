//
//  PTFPSTool.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 2024/5/26.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import ptools
#endif

@MainActor
private final class PTFPSDisplayLinkProxy: NSObject {
    weak var owner: PTFPSTool?

    @objc func tick(_ link: CADisplayLink) {
        guard let owner else {
            link.invalidate()
            return
        }
        owner.displayLinkTick(link: link)
    }
}

@MainActor
@objcMembers
public class PTFPSTool: NSObject {
    public static let shared = PTFPSTool.init()
    
    var fpsValue:NSInteger = 0
    open var fpsHandle:((_ fps:NSInteger) -> Void)?
    open var closed:Bool = true
    
    private var displayLink : CADisplayLink?
    private lazy var displayLinkProxy: PTFPSDisplayLinkProxy = {
        let proxy = PTFPSDisplayLinkProxy()
        proxy.owner = self
        return proxy
    }()
    private var lastTime: TimeInterval = 0
    private var count: NSInteger = 0
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    public override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(applicationDidBecomeActiveNotification), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(applicationWillResignActiveNotification), name: UIApplication.willResignActiveNotification, object: nil)
    }
    
    func createUI() {
        if displayLink == nil {
            displayLink = CADisplayLink(target: displayLinkProxy,
                                        selector: #selector(PTFPSDisplayLinkProxy.tick(_:)))
            displayLink?.isPaused = false
            displayLink?.add(to: RunLoop.main, forMode: .common)
        }
        closed = false
    }
    
    func displayLinkTick(link:CADisplayLink) {
        guard !closed else { return }
        if lastTime == 0 {
            lastTime = link.timestamp
            return
        }
        
        count += 1
        let interval = link.timestamp - lastTime
        if interval < 1 {
            return
        }
        lastTime = link.timestamp
        let fps = Double(count) / interval
        count = 0
              
        fpsValue = NSInteger(fps)
        fpsHandle?(NSInteger(round(fps)))
    }
    
    ///开启
    public func open() {
        createUI()
        lastTime = 0
        count = 0
        displayLink?.isPaused = false
    }
    
    ///关闭
    public func close() {
        displayLink?.invalidate()
        displayLink = nil
        closed = true
        lastTime = 0
        count = 0
        fpsValue = 0
    }
    
    func applicationDidBecomeActiveNotification() {
        if !closed, let dp = displayLink {
            dp.isPaused = false
        }
    }
    
    func applicationWillResignActiveNotification() {
        if let dp = displayLink {
            dp.isPaused = true
        }
        lastTime = 0
        count = 0
    }
}
