import UIKit
import QuartzCore

/// CarLink 首页连接过程的 4 个状态节点。
enum CarLinkStep: Int, CaseIterable, Hashable {
    case bluetooth, wifi, carlink, display

    var title: String {
        switch self {
        case .bluetooth: return CWL("蓝牙配对")
        case .wifi: return CWL("WiFi组网")
        case .carlink: return CWL("CarLink连接")
        case .display: return CWL("车机出画")
        }
    }

    var symbolName: String {
        switch self {
        case .bluetooth: return "antenna.radiowaves.left.and.right"
        case .wifi: return "wifi"
        case .carlink: return "link"
        case .display: return "play.rectangle.fill"
        }
    }
}

enum CarLinkStepState: Equatable, Hashable {
    case pending, active, success, failure
}

/// 单个状态节点：圆形渐变图标 + 状态角标 + 下方文字。
final class CarLinkStepNode: UIView {
    private let iconWrap = UIView()
    private let iconContainer = UIView()
    private let gradientLayer = CAGradientLayer()
    private let iconView = UIImageView()
    private let badgeView = UIView()
    private let badgeIcon = UIImageView()
    private let titleLabel = UILabel()
    private let step: CarLinkStep
    private var state: CarLinkStepState = .pending

    init(step: CarLinkStep) {
        self.step = step
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        isAccessibilityElement = true
        accessibilityLabel = step.title

        iconWrap.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.layer.cornerRadius = 17
        iconContainer.layer.cornerCurve = .continuous
        iconContainer.clipsToBounds = false
        gradientLayer.cornerRadius = 17
        gradientLayer.cornerCurve = .continuous
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 1, y: 1)
        iconContainer.layer.insertSublayer(gradientLayer, at: 0)

        let symbolConfig = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        iconView.image = UIImage(systemName: step.symbolName, withConfiguration: symbolConfig)
            ?? UIImage(systemName: "circle.fill", withConfiguration: symbolConfig)
        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = .white
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iconView)

        badgeView.translatesAutoresizingMaskIntoConstraints = false
        badgeView.layer.cornerRadius = 7
        badgeView.layer.borderWidth = 1.5
        badgeView.isHidden = true
        badgeIcon.contentMode = .scaleAspectFit
        badgeIcon.translatesAutoresizingMaskIntoConstraints = false
        badgeView.addSubview(badgeIcon)

        titleLabel.text = step.title
        titleLabel.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 11, weight: .medium))
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.72
        titleLabel.numberOfLines = 1
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [iconWrap, titleLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        iconWrap.addSubview(iconContainer)
        iconWrap.addSubview(badgeView)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),

            iconWrap.widthAnchor.constraint(equalToConstant: 32),
            iconWrap.heightAnchor.constraint(equalToConstant: 32),
            iconContainer.centerXAnchor.constraint(equalTo: iconWrap.centerXAnchor),
            iconContainer.centerYAnchor.constraint(equalTo: iconWrap.centerYAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 34),
            iconContainer.heightAnchor.constraint(equalToConstant: 34),

            iconView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            badgeView.widthAnchor.constraint(equalToConstant: 14),
            badgeView.heightAnchor.constraint(equalToConstant: 14),
            badgeView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 1),
            badgeView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: 1),
            badgeIcon.centerXAnchor.constraint(equalTo: badgeView.centerXAnchor),
            badgeIcon.centerYAnchor.constraint(equalTo: badgeView.centerYAnchor),
            badgeIcon.widthAnchor.constraint(equalToConstant: 8),
            badgeIcon.heightAnchor.constraint(equalToConstant: 8),

            titleLabel.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor)
        ])

        apply(currentState: .pending)
    }

    required init?(coder: NSCoder) { fatalError(CWL("不支持从 Storyboard 创建 CarLinkStepNode")) }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = iconContainer.bounds
        iconContainer.layer.shadowPath = UIBezierPath(ovalIn: iconContainer.bounds).cgPath
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        apply(currentState: state)
    }

    func iconCenter(in view: UIView) -> CGPoint {
        iconContainer.convert(CGPoint(x: iconContainer.bounds.midX, y: iconContainer.bounds.midY), to: view)
    }

    func apply(currentState newState: CarLinkStepState) {
        state = newState
        let trait = traitCollection
        let primary: UIColor
        let secondary: UIColor
        let borderColor: UIColor
        let shadowColor: UIColor?
        let shadowOpacity: Float
        let shadowRadius: CGFloat

        switch newState {
        case .pending:
            primary = UIColor.systemGray4.withAlphaComponent(0.55)
            secondary = UIColor.systemGray5
            borderColor = .clear
            shadowColor = nil
            shadowOpacity = 0
            shadowRadius = 0
            iconView.tintColor = .secondaryLabel
            titleLabel.textColor = .secondaryLabel
            badgeView.isHidden = true
            accessibilityValue = CWL("未开始")
        case .active:
            primary = UIColor.systemBlue
            secondary = UIColor(red: 0.25, green: 0.58, blue: 1.0, alpha: 1)
            borderColor = UIColor.systemBlue.withAlphaComponent(0.30)
            shadowColor = .systemBlue
            shadowOpacity = 0.30
            shadowRadius = 6
            iconView.tintColor = .white
            titleLabel.textColor = .systemBlue
            badgeView.isHidden = true
            accessibilityValue = CWL("进行中")
        case .success:
            primary = UIColor.systemGreen
            secondary = UIColor(red: 0.18, green: 0.76, blue: 0.42, alpha: 1)
            borderColor = .clear
            shadowColor = .systemGreen
            shadowOpacity = 0.20
            shadowRadius = 5
            iconView.tintColor = .white
            titleLabel.textColor = .label
            badgeView.isHidden = false
            badgeView.backgroundColor = .systemBackground
            badgeView.layer.borderColor = UIColor.systemGreen.cgColor
            badgeIcon.image = UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 7, weight: .bold))
            badgeIcon.tintColor = .systemGreen
            accessibilityValue = CWL("成功")
        case .failure:
            primary = UIColor.systemRed
            secondary = UIColor(red: 1.0, green: 0.36, blue: 0.30, alpha: 1)
            borderColor = .clear
            shadowColor = .systemRed
            shadowOpacity = 0.22
            shadowRadius = 5
            iconView.tintColor = .white
            titleLabel.textColor = .systemRed
            badgeView.isHidden = false
            badgeView.backgroundColor = .systemBackground
            badgeView.layer.borderColor = UIColor.systemRed.cgColor
            badgeIcon.image = UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 7, weight: .bold))
            badgeIcon.tintColor = .systemRed
            accessibilityValue = CWL("失败")
        }

        iconContainer.layer.borderWidth = 1.5
        iconContainer.layer.borderColor = borderColor.resolvedColor(with: trait).cgColor
        iconContainer.layer.shadowColor = shadowColor?.resolvedColor(with: trait).cgColor
        iconContainer.layer.shadowOpacity = shadowOpacity
        iconContainer.layer.shadowRadius = shadowRadius
        iconContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
        iconContainer.layer.shadowPath = UIBezierPath(ovalIn: iconContainer.bounds).cgPath
        gradientLayer.colors = [primary.resolvedColor(with: trait).cgColor, secondary.resolvedColor(with: trait).cgColor]
    }
}

/// 四节点横向时间轴：圆形渐变图标、连接线、文字和状态角标。
final class CarLinkProgressView: UIView {
    private let row = UIStackView()
    private var nodes: [CarLinkStep: CarLinkStepNode] = [:]
    private var states: [CarLinkStep: CarLinkStepState] = [:]
    private var connectors: [CAShapeLayer] = []
    private(set) var currentStep: CarLinkStep?
    private(set) var lastStep: CarLinkStep?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        for _ in 0..<max(0, CarLinkStep.allCases.count - 1) {
            let line = CAShapeLayer()
            line.lineWidth = 2
            line.lineCap = .round
            line.fillColor = UIColor.clear.cgColor
            layer.insertSublayer(line, at: 0)
            connectors.append(line)
        }

        row.axis = .horizontal
        row.spacing = 0
        row.distribution = .fillEqually
        row.alignment = .top
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        for step in CarLinkStep.allCases {
            let node = CarLinkStepNode(step: step)
            nodes[step] = node
            states[step] = .pending
            row.addArrangedSubview(node)
        }

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
        ])
    }

    required init(coder: NSCoder) { fatalError(CWL("不支持从 Storyboard 创建 CarLinkProgressView")) }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: 56)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        row.layoutIfNeeded()
        updateConnectors()
    }

    private func updateConnectors() {
        let ordered = CarLinkStep.allCases
        for (index, line) in connectors.enumerated() {
            guard index + 1 < ordered.count,
                  let from = nodes[ordered[index]],
                  let to = nodes[ordered[index + 1]] else { continue }
            let p0 = from.iconCenter(in: self)
            let p1 = to.iconCenter(in: self)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: p0.x + 17, y: p0.y))
            path.addLine(to: CGPoint(x: p1.x - 17, y: p1.y))
            line.path = path.cgPath
            line.frame = bounds
            switch states[ordered[index]] ?? .pending {
            case .success:
                line.strokeColor = UIColor.systemGreen.withAlphaComponent(0.55).cgColor
            case .active:
                line.strokeColor = UIColor.systemBlue.withAlphaComponent(0.45).cgColor
            case .failure:
                line.strokeColor = UIColor.systemRed.withAlphaComponent(0.35).cgColor
            case .pending:
                line.strokeColor = UIColor.systemGray4.withAlphaComponent(0.65).cgColor
            }
        }
    }

    func reset() {
        dispatchPrecondition(condition: .onQueue(.main))
        for step in CarLinkStep.allCases {
            states[step] = .pending
            nodes[step]?.apply(currentState: .pending)
        }
        currentStep = nil
        lastStep = nil
        updateConnectors()
    }

    func mark(_ step: CarLinkStep, _ state: CarLinkStepState) {
        dispatchPrecondition(condition: .onQueue(.main))
        states[step] = state
        nodes[step]?.apply(currentState: state)
        if state == .active { currentStep = step }
        if state != .pending { lastStep = step }
        if currentStep == step, state == .success || state == .failure { currentStep = nil }
        updateConnectors()
    }

    /// 把最近一个进行中/已完成的节点标红；返回被标红的节点。
    @discardableResult
    func failCurrent() -> CarLinkStep? {
        dispatchPrecondition(condition: .onQueue(.main))
        let target = currentStep ?? lastStep ?? .bluetooth
        mark(target, .failure)
        return target
    }
}
