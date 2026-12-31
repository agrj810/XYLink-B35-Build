import UIKit

/// 关于页「支持作者」：展示赞赏码，可保存到相册后在微信扫一扫中识别。
final class SupportAuthorViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let card = UIView()
    private let qrImage = UIImageView(image: UIImage(named: "SupportAuthorQR"))
    private let explanationLabel = UILabel()
    private let primaryButton = UIButton(type: .system)
    private let secondaryButton = UIButton(type: .system)
    private var saveCompletion: ((Bool) -> Void)?

    init() {
        super.init(nibName: nil, bundle: nil)
        title = CWL("支持作者")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = true
        scrollView.contentInsetAdjustmentBehavior = .always
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = 16
        contentStack.isLayoutMarginsRelativeArrangement = true
        contentStack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 16, leading: 20, bottom: 24, trailing: 20)

        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = .systemBackground
        card.layer.cornerRadius = 20
        card.layer.cornerCurve = .continuous
        card.layer.shadowColor = UIColor.black.withAlphaComponent(0.08).cgColor
        card.layer.shadowOpacity = 1
        card.layer.shadowRadius = 12
        card.layer.shadowOffset = CGSize(width: 0, height: 4)

        qrImage.translatesAutoresizingMaskIntoConstraints = false
        qrImage.contentMode = .scaleAspectFit
        qrImage.clipsToBounds = true
        qrImage.layer.cornerRadius = 12
        qrImage.accessibilityLabel = CWL("微信赞赏码")

        explanationLabel.translatesAutoresizingMaskIntoConstraints = false
        explanationLabel.text = CWL("赞赏完全自愿，感谢每一份心意。可在微信「扫一扫」中从相册选择这张赞赏码。")
        explanationLabel.font = .preferredFont(forTextStyle: .footnote)
        explanationLabel.textColor = .secondaryLabel
        explanationLabel.textAlignment = .center
        explanationLabel.numberOfLines = 0

        var primaryConfig = UIButton.Configuration.filled()
        primaryConfig.title = CWL("保存并打开微信扫一扫")
        primaryConfig.cornerStyle = .large
        primaryConfig.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        primaryButton.configuration = primaryConfig
        primaryButton.addTarget(self, action: #selector(primaryTapped), for: .touchUpInside)

        var secondaryConfig = UIButton.Configuration.tinted()
        secondaryConfig.title = CWL("仅保存到相册")
        secondaryConfig.cornerStyle = .large
        secondaryConfig.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        secondaryButton.configuration = secondaryConfig
        secondaryButton.addTarget(self, action: #selector(secondaryTapped), for: .touchUpInside)

        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        contentStack.addArrangedSubview(card)
        card.addSubview(qrImage)
        contentStack.addArrangedSubview(explanationLabel)
        contentStack.addArrangedSubview(primaryButton)
        contentStack.addArrangedSubview(secondaryButton)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),

            qrImage.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            qrImage.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            qrImage.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            qrImage.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            qrImage.widthAnchor.constraint(equalTo: qrImage.heightAnchor, multiplier: 1096.0 / 1123.0)
        ])
    }

    @objc private func primaryTapped() {
        setButtonsEnabled(false)
        saveQR { [weak self] success in
            guard let self else { return }
            self.setButtonsEnabled(true)
            guard success else { return }
            self.openWeChat()
        }
    }

    @objc private func secondaryTapped() {
        setButtonsEnabled(false)
        saveQR { [weak self] success in
            guard let self else { return }
            self.setButtonsEnabled(true)
            guard success else { return }
            self.alert(CWL("已保存到相册"))
        }
    }

    private func setButtonsEnabled(_ enabled: Bool) {
        primaryButton.isEnabled = enabled
        secondaryButton.isEnabled = enabled
    }

    private func saveQR(completion: @escaping (Bool) -> Void) {
        guard let image = qrImage.image else {
            alert(CWL("赞赏码暂不可用"))
            completion(false)
            return
        }
        saveCompletion = completion
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(saveFinished(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    @objc private func saveFinished(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeMutableRawPointer?) {
        if error != nil {
            alert(CWL("请稍后重试，或检查相册权限及可用存储空间。"))
            saveCompletion?(false)
        } else {
            saveCompletion?(true)
        }
        saveCompletion = nil
    }

    private func openWeChat() {
        guard let url = URL(string: "weixin://") else { return }
        UIApplication.shared.open(url) { success in
            if !success {
                self.alert(CWL("当前设备未能打开微信支付链接。可保存赞赏码，再到微信中识别。"))
            }
        }
    }

    private func alert(_ message: String) {
        let controller = UIAlertController(title: CWL("提示"), message: message, preferredStyle: .alert)
        controller.addAction(UIAlertAction(title: CWL("好"), style: .default))
        present(controller, animated: true)
    }
}
