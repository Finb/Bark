//
//  CryptoSettingController.swift
//  Bark
//
//  Created by huangfeng on 2022/11/10.
//  Copyright © 2022 Fin. All rights reserved.
//

import RxSwift
import UIKit

class CryptoSettingController: BaseViewController<CryptoSettingViewModel> {
    let algorithmFeild = DropBoxView(values: ["AES128", "AES192", "AES256"])
    let modeFeild = DropBoxView(values: ["CBC", "ECB", "GCM"])
    let paddingField = DropBoxView(values: ["pkcs7"])

    private let encodingControl = UISegmentedControl(items: ["UTF-8", "Base64"])
    private var encoding: KeyEncoding = .base64
    private let generateButton = keyAction(title: "generateKey".localized, icon: "wand.and.stars")
    private let copyKeyButton = keyAction(title: "copyEncryptionKey".localized, icon: "doc.on.doc")
    private lazy var keyActions = UIStackView(arrangedSubviews: [generateButton, copyKeyButton])

    private static func keyAction(title: String, icon: String) -> UIButton {
        var config = UIButton.Configuration.tinted()
        config.baseForegroundColor = BKColor.lightBlue.darken3
        config.baseBackgroundColor = BKColor.lightBlue.darken3
        config.cornerStyle = .fixed
        config.background.cornerRadius = 8
        config.title = title
        config.image = UIImage(systemName: icon)
        config.imagePadding = 6
        config.buttonSize = .small
        config.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        config.titleLineBreakMode = .byWordWrapping
        return UIButton(configuration: config)
    }

    private let keyTextField: BorderTextField = {
        let textField = BorderTextField(title: "Key")
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no
        textField.spellCheckingType = .no
        textField.smartQuotesType = .no
        textField.smartDashesType = .no
        textField.accessibilityLabel = "Key"
        return textField
    }()

    let doneButton: BKButton = {
        let btn = BKButton()
        btn.setTitle("done".localized, for: .normal)
        btn.setTitleColor(BKColor.lightBlue.darken3, for: .normal)
        btn.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        btn.fontSize = 14
        return btn
    }()

    let copyButton: UIButton = {
        let btn = GradientButton()
        btn.setTitle("copyExample".localized, for: .normal)
        btn.setTitleColor(UIColor.white, for: .normal)
        btn.titleLabel?.font = UIFont.preferredFont(ofSize: 14, weight: .medium)
        btn.titleLabel?.adjustsFontForContentSizeCategory = true
        btn.layer.cornerRadius = 8
        btn.clipsToBounds = true
        btn.applyGradient(
            withColours: [
                UIColor(r255: 36, g255: 51, b255: 236),
                UIColor(r255: 70, g255: 44, b255: 233)
            ],
            gradientOrientation: .horizontal
        )
        return btn
    }()

    let scrollView = UIScrollView()
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
    }

    override func makeUI() {
        self.title = "encryptionSettings".localized
        self.navigationItem.setRightBarButtonItem(item: UIBarButtonItem(customView: doneButton))

        self.view.addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.left.right.equalTo(self.view.safeAreaLayoutGuide)
        }

        func getTitleLabel(title: String) -> UILabel {
            let label = UILabel()
            label.font = UIFont.preferredFont(ofSize: 14)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = BKColor.grey.darken4
            label.text = title
            return label
        }

        let algorithmLabel = getTitleLabel(title: "algorithm".localized)
        let modeLabel = getTitleLabel(title: "mode".localized)
        let paddingLabel = getTitleLabel(title: "Padding")
        let keyLabel = getTitleLabel(title: "Key")

        self.scrollView.addSubview(algorithmLabel)
        self.scrollView.addSubview(algorithmFeild)

        self.scrollView.addSubview(modeLabel)
        self.scrollView.addSubview(modeFeild)

        self.scrollView.addSubview(paddingLabel)
        self.scrollView.addSubview(paddingField)

        keyTextField.addTarget(self, action: #selector(updateCopyKeyButton), for: .editingChanged)
        keyActions.distribution = .fillEqually
        keyActions.spacing = 10
        copyKeyButton.addTarget(self, action: #selector(copyKey), for: .touchUpInside)
        encodingControl.accessibilityLabel = "keyEncoding".localized
        encodingControl.addTarget(self, action: #selector(changeEncoding), for: .valueChanged)
        generateButton.addTarget(self, action: #selector(generateKey), for: .touchUpInside)
        self.scrollView.addSubview(encodingControl)
        self.scrollView.addSubview(keyActions)
        self.scrollView.addSubview(keyLabel)
        self.scrollView.addSubview(keyTextField)

        self.scrollView.addSubview(copyButton)

        self.view.backgroundColor = UIColor.white

        algorithmLabel.snp.makeConstraints { make in
            make.top.equalTo(24)
            make.left.equalTo(24)
        }
        algorithmFeild.snp.makeConstraints { make in
            make.top.equalTo(algorithmLabel.snp.bottom).offset(5)
            make.left.equalTo(20)
            make.right.equalTo(-20)
            make.height.equalTo(45)
            make.width.equalToSuperview().offset(-40)
        }

        modeLabel.snp.makeConstraints { make in
            make.top.equalTo(algorithmFeild.snp.bottom).offset(20)
            make.left.equalTo(algorithmLabel)
        }
        modeFeild.snp.makeConstraints { make in
            make.left.right.height.equalTo(algorithmFeild)
            make.top.equalTo(modeLabel.snp.bottom).offset(5)
        }

        paddingLabel.snp.makeConstraints { make in
            make.top.equalTo(modeFeild.snp.bottom).offset(20)
            make.left.equalTo(algorithmLabel)
        }
        paddingField.snp.makeConstraints { make in
            make.left.right.height.equalTo(modeFeild)
            make.top.equalTo(paddingLabel.snp.bottom).offset(5)
        }

        encodingControl.snp.makeConstraints { make in
            make.top.equalTo(paddingField.snp.bottom).offset(18)
            make.right.equalTo(paddingField)
            make.left.greaterThanOrEqualTo(keyLabel.snp.right).offset(8)
        }
        keyLabel.snp.makeConstraints { make in
            make.centerY.equalTo(encodingControl)
            make.left.equalTo(algorithmLabel)
        }
        keyTextField.snp.makeConstraints { make in
            make.left.right.height.equalTo(paddingField)
            make.top.equalTo(encodingControl.snp.bottom).offset(8)
        }

        keyActions.snp.makeConstraints { make in
            make.left.right.equalTo(keyTextField)
            make.top.equalTo(keyTextField.snp.bottom).offset(10)
        }
        for button in [generateButton, copyKeyButton] {
            button.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44) }
        }

        copyButton.snp.makeConstraints { make in
            make.left.equalTo(keyTextField)
            make.right.equalTo(keyTextField)
            make.height.greaterThanOrEqualTo(48)
            make.top.equalTo(keyActions.snp.bottom).offset(32)
            make.bottom.equalToSuperview().offset(-24)
        }

        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(resign)))
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = max(generateButton.intrinsicContentSize.width, copyKeyButton.intrinsicContentSize.width)
        let axis: NSLayoutConstraint.Axis = width * 2 + keyActions.spacing > keyActions.bounds.width ? .vertical : .horizontal
        if keyActions.axis != axis { keyActions.axis = axis }
    }

    private func setKey(_ key: String, encoding: KeyEncoding) {
        self.encoding = encoding
        encodingControl.selectedSegmentIndex = encoding == .base64 ? 1 : 0
        keyTextField.text = key
        updateCopyKeyButton()
        if let algorithm = Algorithm(rawValue: algorithmFeild.currentValue ?? "") {
            keyTextField.placeholder = encoding.prompt(byteCount: algorithm.keyLength)
        }
    }

    @objc private func updateCopyKeyButton() {
        copyKeyButton.isEnabled = keyTextField.hasText
    }

    private func confirmReplacement(_ message: String, action: @escaping () -> Void) {
        guard keyTextField.hasText else {
            action()
            return
        }
        let alert = UIAlertController(title: message, message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel".localized, style: .cancel))
        alert.addAction(UIAlertAction(title: "confirm".localized, style: .destructive) { _ in action() })
        present(alert, animated: true)
    }

    @objc private func changeEncoding() {
        let requested: KeyEncoding = encodingControl.selectedSegmentIndex == 1 ? .base64 : .utf8
        guard requested != encoding else { return }
        encodingControl.selectedSegmentIndex = encoding == .base64 ? 1 : 0
        confirmReplacement("clearKeyOnEncodingChange".localized) { [weak self] in
            self?.setKey("", encoding: requested)
        }
    }

    @objc private func copyKey() {
        guard keyTextField.hasText else { return }
        UIPasteboard.general.string = keyTextField.text
        HUDSuccess("Copy".localized)
    }

    @objc private func generateKey() {
        guard let algorithm = Algorithm(rawValue: algorithmFeild.currentValue ?? "") else { return }
        confirmReplacement("replaceKeyOnGeneration".localized) { [weak self] in
            do {
                let key = try algorithm.generateBase64Key()
                self?.setKey(key, encoding: .base64)
            } catch {
                HUDError(error.rawString())
            }
        }
    }

    @objc func resign() {
        self.view.endEditing(true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = BKColor.white
    }

    override func bindViewModel() {
        func getFieldValues() -> CryptoSettingFields {
            return CryptoSettingFields(
                algorithm: self.algorithmFeild.currentValue!,
                mode: self.modeFeild.currentValue!,
                padding: self.paddingField.currentValue!,
                key: self.keyTextField.text,
                keyEncoding: self.encoding
            )
        }

        let output = viewModel.transform(input: CryptoSettingViewModel.Input(
            algorithmChanged: self.algorithmFeild
                .rx
                .currentValueChanged
                .compactMap { $0 }
                .asDriver(onErrorDriveWith: .empty()),
            modeChanged: self.modeFeild
                .rx
                .currentValueChanged
                .compactMap { $0 }
                .asDriver(onErrorDriveWith: .empty()),
            copyScript: copyButton
                .rx
                .tap
                .map { getFieldValues() }
                .asDriver(onErrorDriveWith: .empty()),

            done: doneButton
                .rx
                .tap
                .map { getFieldValues() }
                .asDriver(onErrorDriveWith: .empty())
        ))

        output.initial.drive(onNext: { [weak self] val in
            self?.algorithmFeild.values = val.algorithmList.map { $0.rawValue }
            self?.modeFeild.values = val.modeList
            self?.paddingField.values = val.paddingList
            let fields = val.initialFields
            // Use the recommanded e2e encryption algo, and align with watchOS
            self?.algorithmFeild.currentValue = fields?.algorithm ?? Algorithm.aes256.rawValue
            self?.modeFeild.currentValue = fields?.mode ?? "GCM"
            self?.setKey(fields?.key ?? "", encoding: fields?.encoding ?? .base64)
        }).disposed(by: rx.disposeBag)

        output.modeListChanged.drive(onNext: { [weak self] modes in
            guard let self, self.modeFeild.values != modes else { return }
            self.modeFeild.values = modes
        }).disposed(by: rx.disposeBag)

        output.paddingListChanged
            .drive(self.paddingField.rx.values)
            .disposed(by: rx.disposeBag)

        output.keyLengthChanged.drive(onNext: { [weak self] keyLength in
            guard let self else { return }
            self.keyTextField.placeholder = self.encoding.prompt(byteCount: keyLength)
        }).disposed(by: rx.disposeBag)

        output.showSnackbar.drive(onNext: { text in
            HUDError(text)
        }).disposed(by: rx.disposeBag)

        output.done.drive(onNext: { [weak self] in
            self?.navigationController?.dismiss(animated: true)
        }).disposed(by: rx.disposeBag)

        output.copy.drive(onNext: { text in
            UIPasteboard.general.string = text
            HUDSuccess("Copy".localized)
        }).disposed(by: rx.disposeBag)
    }
}
