//
//  SoundsViewController.swift
//  Bark
//
//  Created by huangfeng on 2020/9/14.
//  Copyright © 2020 Fin. All rights reserved.
//

import AVFAudio
import AVKit
import Material
import UIKit

import NSObject_Rx
import RxCocoa
import RxDataSources
import RxSwift

class SoundsViewController: BaseViewController<SoundsViewModel> {
    let closeButton: BKButton = {
        let closeButton = BKButton()
        closeButton.setImage(UIImage(named: "baseline_keyboard_arrow_down_black_24pt")?.withRenderingMode(.alwaysTemplate), for: .normal)
        closeButton.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        closeButton.hitTestSlop = UIEdgeInsets(top: -10, left: -10, bottom: -10, right: -10)
        closeButton.tintColor = BKColor.grey.darken4
        closeButton.accessibilityLabel = "close".localized
        return closeButton
    }()

    let tableView: UITableView = {
        let tableView = UITableView(frame: CGRect.zero, style: .insetGrouped)
        tableView.backgroundColor = BKColor.background.primary
        tableView.register(SoundCell.self, forCellReuseIdentifier: "\(SoundCell.self)")
        tableView.register(AddSoundCell.self, forCellReuseIdentifier: "\(AddSoundCell.self)")
        return tableView
    }()
    
    // 上传铃声文件事件序列
    let importSoundActionRelay = PublishRelay<URL>()
    // 当前正在播放的音频资源ID
    var currentSoundID: SystemSoundID = 0
    // 当前正在播放的音频文件ULRL
    var playingAudio: CFURL?

    override func makeUI() {
        self.title = "notificationSound".localized

        navigationItem.setRightBarButtonItem(item: UIBarButtonItem(customView: closeButton))

        self.view.addSubview(self.tableView)
        self.tableView.delegate = self
        self.tableView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        closeButton.rx.tap.subscribe(onNext: { [weak self] _ in
            self?.dismiss(animated: true, completion: nil)
        }).disposed(by: rx.disposeBag)
    }

    override func bindViewModel() {
        let output = viewModel.transform(
            input: SoundsViewModel.Input(
                soundSelected: self.tableView.rx.modelSelected(SoundItem.self).asDriver(),
                importSound: self.importSoundActionRelay.asDriver(onErrorDriveWith: .empty()),
                soundDeleted: self.tableView.rx.modelDeleted(SoundItem.self).asDriver()
            )
        )

        let dataSource = RxTableViewSectionedReloadDataSource<SectionModel<String, SoundItem>> { _, tableView, _, item -> UITableViewCell in
            switch item {
            case .sound(let model):
                guard let cell = tableView.dequeueReusableCell(withIdentifier: "\(SoundCell.self)") as? SoundCell else {
                    return UITableViewCell()
                }
                cell.bindViewModel(model: model)
                return cell
            case .addSound:
                guard let cell = tableView.dequeueReusableCell(withIdentifier: "\(AddSoundCell.self)") else {
                    return UITableViewCell()
                }
                return cell
            }
        } titleForHeaderInSection: { dataSource, section in
            return dataSource[section].model
        } canEditRowAtIndexPath: { dataSource, indexPath in
            guard indexPath.section == 0 else {
                return false
            }
            guard case SoundItem.sound = dataSource[indexPath.section].items[indexPath.row] else {
                return false
            }
            return true
        }

        output.audios
            .bind(to: tableView.rx.items(dataSource: dataSource))
            .disposed(by: rx.disposeBag)

        output.copyNameAction.drive(onNext: { [unowned self] name in
            UIPasteboard.general.string = name.trimmingCharacters(in: .whitespacesAndNewlines)
            self.navigationController?.showSnackbar(text: "Copy".localized)
        }).disposed(by: rx.disposeBag)

        output.playAction.drive(onNext: { url in
            /// 先结束正在播放的音频
            AudioServicesDisposeSystemSoundID(self.currentSoundID)
            /// 如果重复点击了当前音频，结束播放
            if self.playingAudio == url {
                self.playingAudio = nil
                self.currentSoundID = 0
                return
            }
            self.playingAudio = url
            AudioServicesCreateSystemSoundID(url, &self.currentSoundID)
            AudioServicesPlaySystemSoundWithCompletion(self.currentSoundID) {
                /// 判断是否是当前播放的音频，防止逻辑错误
                if self.playingAudio == url {
                    AudioServicesDisposeSystemSoundID(self.currentSoundID)
                    self.playingAudio = nil
                    self.currentSoundID = 0
                }
            }
        }).disposed(by: rx.disposeBag)
        
        output.pickerFile.drive(onNext: { [unowned self] _ in
            self.pickerSoundFile()
        }).disposed(by: rx.disposeBag)
    }
}

extension SoundsViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return 40
    }

    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        guard section == 0 else {
            return 0
        }
        return "uploadSoundNoticeFullText".localized.count <= 30 ? 50 : 60
    }
    
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let sectionTitle = tableView.dataSource?.tableView?(tableView, titleForHeaderInSection: section) ?? ""
        
        let view = UIView()
        
        let label = UILabel()
        label.text = sectionTitle.localized
        label.fontSize = 14
        label.textColor = BKColor.grey.darken3
        view.addSubview(label)
        label.snp.makeConstraints { make in
            make.left.equalTo(12)
            make.centerY.equalToSuperview()
        }
        
        return view
    }

    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard section == 0 else {
            return nil
        }
        let view = UIView()

        let label = UILabel()
        label.text = "uploadSoundNoticeFullText".localized
        label.font = UIFont.preferredFont(ofSize: 14)
        label.textColor = BKColor.grey.darken3
        label.numberOfLines = 0
        view.addSubview(label)
        label.snp.makeConstraints { make in
            make.left.equalTo(12)
            make.right.equalTo(-12)
            make.top.equalTo(12)
        }

        return view
    }
}

extension SoundsViewController: UIDocumentPickerDelegate {
    /// 选择铃声文件
    func pickerSoundFile() {
        if #available(iOS 14.0, *) {
            /// 直接修改文件扩展为 .audio iOS 支持的音频格式
            let documentPicker = UIDocumentPickerViewController(forOpeningContentTypes: [.audio])
            documentPicker.delegate = self
            documentPicker.allowsMultipleSelection = false
            documentPicker.modalPresentationStyle = .pageSheet
            self.present(documentPicker, animated: true, completion: nil)
        } else {
            self.showSnackbar(text: "Requires iOS 14")
        }
    }
    
    // 文件选择完成回调
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }

        let fileCoordinator = NSFileCoordinator()
        fileCoordinator.coordinate(readingItemAt: url, error: nil) { url in
            // caf 文件直接导入，其他格式先转换为 caf
            if url.pathExtension.lowercased() == "caf" {
                self.importSoundActionRelay.accept(url)
            } else if let cafURL = self.convertAudioToCAF(inputURL: url) {
                self.importSoundActionRelay.accept(cafURL)
            } else {
                self.navigationController?.showSnackbar(text: "soundImportFailed".localized)
            }
        }
    }

    /// 将音频文件转换为 16bit PCM CAF 格式，最长保留 29.9 秒
    /// - Parameter inputURL: 输入音频文件的 URL
    /// - Returns: 转换后的 CAF 文件 URL，如果转换失败则返回 nil
    func convertAudioToCAF(inputURL: URL) -> URL? {
        do {
            let inputFile = try AVAudioFile(forReading: inputURL)
            let format = inputFile.processingFormat
            let frameCount = AVAudioFrameCount(min(inputFile.length, AVAudioFramePosition(29.9 * format.sampleRate)))
            guard frameCount > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)
            else {
                return nil
            }
            try inputFile.read(into: buffer)

            let outputURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(inputURL.deletingPathExtension().lastPathComponent)
                .appendingPathExtension("caf")
            try? FileManager.default.removeItem(at: outputURL)

            let outputFile = try AVAudioFile(forWriting: outputURL, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ])
            try outputFile.write(from: buffer)
            return outputURL
        } catch {
            return nil
        }
    }
}
