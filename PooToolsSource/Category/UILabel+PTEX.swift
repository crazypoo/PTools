//
//  UILabel+PTEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 17/1/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit

// A display link retains its target.  Keeping the label weak here prevents a
// counting animation from retaining a detached label until the next tick.
@MainActor
private final class PTUILabelCountDisplayLinkProxy: NSObject {
    weak var label: UILabel?
    let generation: UInt

    init(label: UILabel, generation: UInt) {
        self.label = label
        self.generation = generation
        super.init()
    }

    @objc func tick(_ link: CADisplayLink) {
        guard let label else {
            link.invalidate()
            return
        }
        label.updateCountValue(timestamp: link.timestamp, generation: generation)
    }
}

public extension UILabel {
    @MainActor
    private struct AssociatedKey {
        static var startTime: CFTimeInterval = 0
        static var fromValue: Double = 0
        static var toValue: Double = 0
        static var duration: Double = 0
        static var displayLink: UInt8 = 0
        static var countGeneration: UInt8 = 0
        static var formatter = 998
        static var enableCopy:Int = 1
        static var copyTapDuration:Float = 0.5
    }
    private var startTime: CFTimeInterval {
        get {
            objc_getAssociatedObject(self, &AssociatedKey.startTime) as? CFTimeInterval ?? 0
        } set {
            objc_setAssociatedObject(self, &AssociatedKey.startTime, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    private var fromValue: Double {
        get {
            objc_getAssociatedObject(self, &AssociatedKey.fromValue) as? Double ?? 0
        } set {
            objc_setAssociatedObject(self, &AssociatedKey.fromValue, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    private var toValue: Double {
        get {
            objc_getAssociatedObject(self, &AssociatedKey.toValue) as? Double ?? 0
        } set {
            objc_setAssociatedObject(self, &AssociatedKey.toValue, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    private var duration: Double {
        get {
            objc_getAssociatedObject(self, &AssociatedKey.duration) as? Double ?? 0
        } set {
            objc_setAssociatedObject(self, &AssociatedKey.duration, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    private var displayLink: CADisplayLink? {
        get {
            objc_getAssociatedObject(self, &AssociatedKey.displayLink) as? CADisplayLink
        } set {
            objc_setAssociatedObject(self, &AssociatedKey.displayLink, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    private var countGeneration: UInt {
        get {
            objc_getAssociatedObject(self, &AssociatedKey.countGeneration) as? UInt ?? 0
        } set {
            objc_setAssociatedObject(self, &AssociatedKey.countGeneration, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    private var formatter: String? {
        get {
            objc_getAssociatedObject(self, &AssociatedKey.formatter) as? String
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKey.formatter, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    //MARK: 數字跳動
    ///數字跳動
    /// - Parameters:
    ///   - fromValue: 從什麼數值開始
    ///   - to: 到哪個數值
    ///   - duration: 動畫時間
    ///   - formatter: 格式化(默認".2f")
    @objc func count(fromValue: Double,
                     to: Double,
                     duration: Double,
                     formatter:String? = "%.2f") {
        cancelCountAnimation()

        let targetValue = to.isFinite ? to : (fromValue.isFinite ? fromValue : 0)
        guard duration.isFinite, duration > 0, fromValue.isFinite, to.isFinite else {
            text = String(format: formatter ?? "%.2f", targetValue)
            return
        }
        startTime = CACurrentMediaTime()
        self.fromValue = fromValue
        toValue = to
        self.duration = duration
        self.formatter = formatter
        countGeneration &+= 1
        let generation = countGeneration
        let proxy = PTUILabelCountDisplayLinkProxy(label: self, generation: generation)
        displayLink = CADisplayLink(target: proxy, selector: #selector(PTUILabelCountDisplayLinkProxy.tick(_:)))
        displayLink?.add(to: .main, forMode: .default)
    }

    @objc func cancelCountAnimation() {
        countGeneration &+= 1
        displayLink?.invalidate()
        displayLink = nil
    }

    fileprivate func updateCountValue(timestamp: CFTimeInterval, generation: UInt) {
        guard generation == countGeneration else {
            displayLink?.invalidate()
            displayLink = nil
            return
        }

        let now = timestamp.isFinite ? timestamp : CACurrentMediaTime()
        let elapsedTime = now - startTime
        guard elapsedTime.isFinite, duration.isFinite, duration > 0 else {
            text = String(format: formatter ?? "%.2f", toValue)
            cancelCountAnimation()
            return
        }
        if elapsedTime >= duration {
            text = String(format: formatter ?? "%.2f", toValue)
            cancelCountAnimation()
            return
        }
        let percentage = elapsedTime / duration
        let value = fromValue + percentage * (toValue - fromValue)

        guard value.isFinite else {
            text = String(format: formatter ?? "%.2f", toValue)
            cancelCountAnimation()
            return
        }
        text = String(format: formatter ?? "%.2f", value)
    }
    
    //MARK: 計算文字的Size
    ///計算文字的Size
    /// - Parameters:
    ///   - lineSpacing: 行距
    ///   - height:
    ///   - width:
    ///   - height:
    /// - Returns: Size
    @objc func sizeFor(lineSpacing:CGFloat = 2.5,
                       height:CGFloat = CGFloat.greatestFiniteMagnitude,
                       width:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGSize {
        guard let text = self.text, let font = self.font else { return .zero }
        
        // 直接呼叫 String 的共用方法
        return text.boundingSize(font: font,
                                 lineSpacing: lineSpacing,
                                 lineBreakMode: self.lineBreakMode,
                                 width: width,
                                 height: height)
    }
    
    func layoutDynamicHeight(x: CGFloat, y: CGFloat, width: CGFloat) {
        frame = CGRect(x: x, y: y, width: width, height: frame.height)
        sizeToFit()
        if frame.width != width {
            frame = .init(x: x, y: y, width: width, height: frame.height)
        }
    }
    
    //MARK: 设置字与字自荐的间隔
    ///设置字与字自荐的间隔
    var letterSpace: CGFloat {
        set {
            let attributedString: NSMutableAttributedString
            if let currentAttrString = attributedText {
                attributedString = NSMutableAttributedString(attributedString: currentAttrString)
            } else {
                attributedString = NSMutableAttributedString(string: text ?? "")
                text = nil
            }
            attributedString.addAttribute(NSAttributedString.Key.kern, value: newValue, range: NSRange(location: 0, length: attributedString.length))
            attributedText = attributedString
        }
        get {
            if let currentLetterSpace = attributedText?.attribute(NSAttributedString.Key.kern, at: 0, effectiveRange: .none) as? CGFloat {
                return currentLetterSpace
            } else {
                return 0
            }
        }
    }
    
    //根據既定的大小來獲取可以顯示的行數
    func getVisibleLine() -> Int {
        let labelWidth = self.frame.size.width
        let labelHeight = self.frame.size.height
        let labelFont = self.font ?? UIFont.systemFont(ofSize: UIFont.labelFontSize)
        let labelText = self.text ?? ""

        guard labelWidth.isFinite, labelWidth > 0,
              labelHeight.isFinite, labelHeight >= 0,
              labelFont.lineHeight.isFinite, labelFont.lineHeight > 0 else {
            return 0
        }
        let maxSize = CGSize(width: labelWidth, height: CGFloat.greatestFiniteMagnitude)
        let textRect = (labelText as NSString).boundingRect(with: maxSize,
                                                            options: .usesLineFragmentOrigin,
                                                            attributes: [NSAttributedString.Key.font: labelFont],
                                                            context: nil)

        guard textRect.height.isFinite, textRect.height >= 0 else { return 0 }
        let rawNumberOfLines = ceil(textRect.height / labelFont.lineHeight)
        guard rawNumberOfLines.isFinite, rawNumberOfLines >= 0,
              let numberOfLines = Int(exactly: rawNumberOfLines) else { return 0 }

        let rawVisibleLines = floor(labelHeight / labelFont.lineHeight)
        guard rawVisibleLines.isFinite, rawVisibleLines >= 0,
              let visibleLineCount = Int(exactly: rawVisibleLines) else { return 0 }
        return min(numberOfLines, visibleLineCount)
    }

}

public extension UILabel {
    
    ///是否允许有复制功能
    var enableCopy:Bool {
        get {
            guard let value = objc_getAssociatedObject(self, &AssociatedKey.enableCopy) else {
                return false
            }
            guard let enabledCopy = value as? Int else {
                return false
            }
            return enabledCopy.toBool()
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKey.enableCopy, newValue, .OBJC_ASSOCIATION_ASSIGN)
            self.attachLongPressGesture()
        }
    }
    
    ///设置按压时间，长按指定时间后出现复制按钮
    var copyPressDuration: Float {
        get {
            guard let value = objc_getAssociatedObject(self, &AssociatedKey.copyTapDuration) else {
                return 0.5
            }
            guard let pressDuration = value as? Float else {
                return 0.5
            }
            return pressDuration
        }
        set {
           objc_setAssociatedObject(self, &AssociatedKey.copyTapDuration, newValue, .OBJC_ASSOCIATION_ASSIGN)
        }
    }

    override var canBecomeFirstResponder: Bool {
        return true
    }
    
    ///附加长按手势
    private func attachLongPressGesture() {
        guard self.enableCopy else { return }
        self.isUserInteractionEnabled = true
        let longPressGesture = UILongPressGestureRecognizer { sender in
            self.becomeFirstResponder()
            
            let menuItems = PTEditMenuAction(title: "copy") {
                Task { @MainActor in
                    let text = self.text ?? self.attributedText?.string ?? ""
                    if !text.stringIsEmpty() {
                        text.copyToPasteboard()
                    }
                }
            }
            self.pt_bindEditMenu(actions: [menuItems])
        }
        let pressDuration = self.copyPressDuration != 0.5 ? self.copyPressDuration : 0.5
        longPressGesture.minimumPressDuration = TimeInterval(pressDuration)
        self.addGestureRecognizer(longPressGesture)

    }
    
    @objc func getLabelSize(width:CGFloat = CGFloat.greatestFiniteMagnitude,
                            height:CGFloat = CGFloat.greatestFiniteMagnitude) -> CGSize {
        guard let currentText = text,
              !currentText.stringIsEmpty(),
              let font else { return .zero }
        return UIView.sizeFor(string: currentText, font: font, height: height, width: width)
    }
    
    @objc func getLabelWidth(height:CGFloat) -> CGFloat {
        getLabelSize(height: height).width
    }
    
    @objc func getLabelHeight(width:CGFloat) -> CGFloat {
        getLabelSize(width: width).height
    }
}

//MARK: 其他的基本扩展
public extension PTPOP where Base: UILabel {
    
    //MARK: 获取已知 frame 的 label 的文本行数 & 每一行内容
    ///获取已知 frame 的 label 的文本行数 & 每一行内容
    /// - Parameters:
    ///   - lineSpace: 行间距
    ///   - textSpace: 字间距，默认为0.0
    ///   - paraSpace: 段间距，默认为0.0
    /// - Returns: label 的文本行数 & 每一行内容
    @MainActor func linesCountAndLinesContent(lineSpace: CGFloat, 
                                   textSpace: CGFloat = 0.0,
                                   paraSpace: CGFloat = 0.0) -> (Int?, [String]?) {
        accordWidthLinesCountAndLinesContent(accordWidth: base.frame.size.width, lineSpace: lineSpace, textSpace: textSpace, paraSpace: paraSpace)
    }
    
    //MARK: 获取已知 width 的 label 的文本行数 & 每一行内容
    ///获取已知 width 的 label 的文本行数 & 每一行内容
    /// - Parameters:
    ///   - accordWidth: label 的 width
    ///   - lineSpace: 行间距
    ///   - textSpace: 字间距，默认为0.0
    ///   - paraSpace: 段间距，默认为0.0
    /// - Returns: description
    @MainActor func accordWidthLinesCountAndLinesContent(accordWidth: CGFloat, 
                                              lineSpace: CGFloat,
                                              textSpace: CGFloat = 0.0,
                                              paraSpace: CGFloat = 0.0) -> (Int?, [String]?) {
        guard let t = base.text, let f = base.font else {return (0, nil)}
        let align = base.textAlignment
        let c_fn = f.fontName as CFString
        let fp = f.pointSize
        let c_f = CTFontCreateWithName(c_fn, fp, nil)
        
        let contentDict = UILabel.pt.genTextStyle(text: t as NSString, linebreakmode: NSLineBreakMode.byCharWrapping, align: align, font: f, lineSpace: lineSpace, textSpace: textSpace, paraSpace: paraSpace)
        
        let attr = NSMutableAttributedString(string: t)
        let range = NSRange(location: 0, length: attr.length)
        attr.addAttributes(contentDict, range: range)
        
        attr.addAttribute(NSAttributedString.Key.font, value: c_f, range: range)
        let frameSetter = CTFramesetterCreateWithAttributedString(attr as CFAttributedString)
        
        let path = CGMutablePath()
        /// 2.5 是经验误差值
        path.addRect(CGRect(x: 0, y: 0, width: accordWidth - 2.5, height: CGFloat(MAXFLOAT)))
        let framef = CTFramesetterCreateFrame(frameSetter, CFRangeMake(0, 0), path, nil)
        let lines = CTFrameGetLines(framef)
        let lineCount = CFArrayGetCount(lines)
        var lineArr = [String]()
        for index in 0..<lineCount {
            guard let linePointer = CFArrayGetValueAtIndex(lines, index) else { continue }
            // CoreText guarantees that every element returned here is a CTLine.
            // CoreText garantiza que cada elemento devuelto aquí es un CTLine.
            // CoreText 契约保证这里返回的每个元素都是 CTLine。
            let ctLine = unsafeBitCast(linePointer, to: CTLine.self)
            let lineRange = CTLineGetStringRange(ctLine)
            let lineString = t.sub(start: lineRange.location,length: lineRange.length)
            lineArr.append(lineString as String)
        }
        return (lineArr.count, lineArr)
    }
    
    //MARK: 获取第一行内容
    ///获取第一行内容
    @MainActor var firstLineString: String? {
        self.linesCountAndLinesContent(lineSpace: 0.0).1?.first
    }
    
    //MARK: 改变行间距
    ///改变行间距
    /// - Parameters:
    ///  - space: 行间距大小
    @MainActor func changeLineSpace(space: CGFloat) {
        guard let text = base.text,!text.stringIsEmpty() else {
            return
        }
        let attributedString = NSMutableAttributedString(string: text)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = space
        attributedString.addAttribute(NSAttributedString.Key.paragraphStyle, value: paragraphStyle, range: .init(location: 0, length: text.count))
        self.base.attributedText = attributedString
        base.sizeToFit()
    }
    
    //MARK: 改变字间距
    ///改变字间距
    /// - Parameters:
    ///  -  space: 字间距大小
    @MainActor func changeWordSpace(space: CGFloat) {
        guard let text = base.text,!text.stringIsEmpty() else {
            return
        }

        let attributedString = NSMutableAttributedString(string: text, attributes: [NSAttributedString.Key.kern:space])
        let paragraphStyle = NSMutableParagraphStyle()
        attributedString.addAttribute(NSAttributedString.Key.paragraphStyle, value: paragraphStyle, range: .init(location: 0, length: text.count))
        self.base.attributedText = attributedString
        base.sizeToFit()
    }
    
    //MARK: 改变字间距和行间距
    ///改变字间距和行间距
    /// - Parameters:
    ///   - lineSpace: 行间距
    ///   - wordSpace: 字间距
    @MainActor func changeSpace(lineSpace: CGFloat, 
                     wordSpace: CGFloat) {
        guard let text = base.text,!text.stringIsEmpty() else {
            return
        }

        let attributedString = NSMutableAttributedString(string: text, attributes: [NSAttributedString.Key.kern:wordSpace])
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpace
        attributedString.addAttribute(NSAttributedString.Key.paragraphStyle, value: paragraphStyle, range: .init(location: 0, length: text.count))
        self.base.attributedText = attributedString
        base.sizeToFit()
    }
    
    //MARK: label添加中划线
    ///label添加中划线
    /// - Parameters:
    ///   - lineValue: value 越大,划线越粗
    ///   - underlineColor: 中划线的颜色
    @MainActor func centerLineText(lineValue: Int = 1, 
                        underlineColor: UIColor = .black) {
        guard let content = base.text else {
            return
        }
        let arrText = NSMutableAttributedString(string: content)
        arrText.addAttributes([NSAttributedString.Key.strikethroughStyle: lineValue, NSAttributedString.Key.strikethroughColor: underlineColor], range: NSRange(location: 0, length: arrText.length))
        base.attributedText = arrText
    }
    
    //MARK: 设置文本样式
    ///设置文本样式
    /// - Parameters:
    ///   - text: 文字内容
    ///   - linebreakmode: 结尾部分的内容以……方式省略 ( "...wxyz" ,"abcd..." ,"ab...yz")
    ///   - align: 文本对齐方式：（左，中，右，两端对齐，自然）
    ///   - font: 字体大小
    ///   - lineSpace: 字体的行间距
    ///   - textSpace: 设定字符间距，取值为 NSNumber 对象（整数），正值间距加宽，负值间距变窄
    ///   - paraSpace: 段与段之间的间距
    /// - Returns: 返回样式 [NSAttributedString.Key : Any]
    private static func genTextStyle(text: NSString, 
                                     linebreakmode: NSLineBreakMode,
                                     align: NSTextAlignment,
                                     font: UIFont,
                                     lineSpace: CGFloat,
                                     textSpace: CGFloat,
                                     paraSpace: CGFloat) -> [NSAttributedString.Key : Any] {
        let style = NSMutableParagraphStyle()
        // 结尾部分的内容以……方式省略 ( "...wxyz" ,"abcd..." ,"ab...yz")
        /**
         case byWordWrapping = 0       //  以单词为显示单位显示，后面部分省略不显示
         case byCharWrapping = 1        //  以字符为显示单位显示，后面部分省略不显示
         case byClipping = 2                  //  剪切与文本宽度相同的内容长度，后半部分被删除
         case byTruncatingHead = 3      //  前面部分文字以……方式省略，显示尾部文字内容
         case byTruncatingTail = 4         //  结尾部分的内容以……方式省略，显示头的文字内容
         case byTruncatingMiddle = 5    //  中间的内容以……方式省略，显示头尾的文字内容
         */
        style.lineBreakMode = linebreakmode
        // 文本对齐方式：（左，中，右，两端对齐，自然）
        style.alignment = align
        // 字体的行间距
        style.lineSpacing = lineSpace
        // 连字属性 在iOS，唯一支持的值分别为0和1
        style.hyphenationFactor = 1.0
        // 首行缩进
        style.firstLineHeadIndent = 0.0
        // 段与段之间的间距
        style.paragraphSpacing = paraSpace
        // 段首行空白空间
        style.paragraphSpacingBefore = 0.0
        // 整体缩进(首行除外)
        style.headIndent = 0.0
        // 文本行末缩进距离
        style.tailIndent = 0.0
        
        /*
         // 一组NSTextTabs。 内容应按位置排序。 默认值是一个由12个左对齐制表符组成的数组，间隔为28pt ？？？？？
         style.tabStops =
         // 一个布尔值，指示系统在截断文本之前是否可以收紧字符间间距 ？？？？？
         style.allowsDefaultTighteningForTruncation = true
         // 文档范围的默认选项卡间隔 ？？？？？
         style.defaultTabInterval = 1
         // 最低行高（设置最低行高后，如果文本小于20行，会通过增加行间距达到20行的高度）
         style.minimumLineHeight = 10
         // 最高行高（设置最高行高后，如果文本大于10行，会通过降低行间距达到10行的高度）
         style.maximumLineHeight = 20
         //从左到右的书写方向
         style.baseWritingDirection = .leftToRight
         // 在受到最小和最大行高约束之前，自然线高度乘以该因子（如果为正） 多少倍行间距
         style.lineHeightMultiple = 15
         */
        
        let dict = [
            NSAttributedString.Key.font : font, NSAttributedString.Key.paragraphStyle : style, NSAttributedString.Key.kern : textSpace] as [NSAttributedString.Key : Any]
        return dict
    }
    
    //MARK: 获取已知label的文本行数和每一行内容
    ///获取已知label的文本行数和每一行内容
    /// - Returns: 每行的内容
    @MainActor func linesCountAndLinesContent() -> (Int?, [String]?) {
        guard let t = base.text else {return (0, nil)}
        let lodFontName = base.font.fontName == ".SFUI-Regular" ? "TimesNewRomanPSMT" : base.font.fontName
        let fontSize = getFontSizeForLabel()
        let newFont = UIFont(name: lodFontName, size: fontSize) ?? UIFont.systemFont(ofSize: fontSize)
        let c_fn = newFont.fontName as CFString
        let fp = newFont.pointSize
        let c_f = CTFontCreateWithName(c_fn, fp, nil)
 
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byCharWrapping
        let contentDict = [NSAttributedString.Key.paragraphStyle : style] as [NSAttributedString.Key : Any]
        
        let attr = NSMutableAttributedString(string: t)
        let range = NSRange(location: 0, length: attr.length)
        attr.addAttributes(contentDict, range: range)
        attr.addAttribute(NSAttributedString.Key.font, value: c_f, range: range)
        let frameSetter = CTFramesetterCreateWithAttributedString(attr as CFAttributedString)
        
        let path = CGMutablePath()
        /// 2.5 是经验误差值
        path.addRect(CGRect(x: 0, y: 0, width: base.pt.jx_width, height: base.pt.jx_height > (fp * 1.5) ? base.pt.jx_height : fp * 1.5))
        let framef = CTFramesetterCreateFrame(frameSetter, CFRangeMake(0, 0), path, nil)
        let lines = CTFrameGetLines(framef)
        let lineCount = CFArrayGetCount(lines)
        var lineArr = [String]()
        for index in 0..<lineCount {
            guard let linePointer = CFArrayGetValueAtIndex(lines, index) else { continue }
            // CoreText guarantees that every element returned here is a CTLine.
            // CoreText garantiza que cada elemento devuelto aquí es un CTLine.
            // CoreText 契约保证这里返回的每个元素都是 CTLine。
            let ctLine = unsafeBitCast(linePointer, to: CTLine.self)
            let lineRange = CTLineGetStringRange(ctLine)
            let lineString = t.sub(start: lineRange.location, length: lineRange.length)
            lineArr.append(lineString as String)
        }
        return (lineArr.count, lineArr)
    }
    
    //MARK: 获取字体的大小
    ///获取字体的大小
    /// - Returns: 字体大小
    @MainActor func getFontSizeForLabel() -> CGFloat {
        guard let attributedText = base.attributedText, let font = base.font else {
            return base.font?.pointSize ?? UIFont.systemFontSize
        }
        let text = NSMutableAttributedString(attributedString: attributedText)
        text.setAttributes([NSAttributedString.Key.font: font], range: NSMakeRange(0, text.length))
        let context: NSStringDrawingContext = NSStringDrawingContext()
        context.minimumScaleFactor = base.minimumScaleFactor
        text.boundingRect(with: base.frame.size, options: NSStringDrawingOptions.usesLineFragmentOrigin, context: context)
        let adjustedFontSize: CGFloat = font.pointSize * context.actualScaleFactor
        return adjustedFontSize
    }
}
