//
//  ZLPhotoPreviewCell.swift
//  ZLPhotoBrowser
//
//  Created by long on 2020/8/21.
//
//  Copyright (c) 2020 Long Zhang <495181165@qq.com>
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to deal
//  in the Software without restriction, including without limitation the rights
//  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//  copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
//  THE SOFTWARE.

import UIKit
import Photos
import PhotosUI

/// 串行处理预览音频会话，避免在主线程激活或停用。
private final class ZLPreviewAudioSession {
    private static let queue = DispatchQueue(label: "com.artzeco.zl-preview-audio", qos: .userInitiated)
    /// 仅在音频队列访问，旧 Cell 不得停用新 Cell 的会话。
    private static var ownerID: UUID?
    private var requestID: UUID?

    var hasRequest: Bool { requestID != nil }

    deinit {
        deactivate()
    }

    func activate(completion: @escaping (Bool) -> Void) {
        let id = UUID()
        requestID = id
        Self.queue.async { [weak self] in
            let activated: Bool
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback)
                try session.setActive(true)
                Self.ownerID = id
                activated = true
            } catch {
                activated = false
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, requestID == id else { return }
                if !activated { requestID = nil }
                completion(activated)
            }
        }
    }

    func deactivate() {
        guard let id = requestID else { return }
        requestID = nil
        Self.queue.async {
            guard Self.ownerID == id else { return }
            Self.ownerID = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

class ZLPreviewBaseCell: UICollectionViewCell, UIGestureRecognizerDelegate {
    lazy var longGes: UILongPressGestureRecognizer = {
        let ges = UILongPressGestureRecognizer(target: self, action: #selector(longPressAction(_:)))
        ges.minimumPressDuration = 0.5
        ges.delegate = self
        return ges
    }()
    
    var singleTapBlock: (() -> Void)?
    
    var longPressBlock: (() -> Void)? {
        didSet {
            if longPressBlock != nil {
                if longGes.view == nil {
                    contentView.addGestureRecognizer(longGes)
                }
            } else {
                removeGestureRecognizer(longGes)
            }
        }
    }
    
    var currentImage: UIImage? { nil }
    
    var scrollView: UIScrollView? { nil }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        NotificationCenter.default.addObserver(self, selector: #selector(previewVCScroll), name: ZLPhotoPreviewController.previewVCScrollNotification, object: nil)
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    @objc func previewVCScroll() {}
    
    func willDisplay() {}
    
    func didEndDisplaying() {}
    
    func resizeImageView(imageView: UIImageView, asset: PHAsset) {
        let size = CGSize(width: asset.pixelWidth, height: asset.pixelHeight)
        var frame: CGRect = .zero
        
        let viewW = bounds.width
        let viewH = bounds.height
        
        var width = viewW
        
        // video和livephoto没必要处理长图和宽图
        if UIApplication.shared.zl.isLandscape {
            let height = viewH
            frame.size.height = height
            
            let imageWHRatio = size.width / size.height
            let viewWHRatio = viewW / viewH
            
            if imageWHRatio > viewWHRatio {
                frame.size.width = floor(height * imageWHRatio)
                if frame.size.width > viewW {
                    frame.size.width = viewW
                    frame.size.height = viewW / imageWHRatio
                }
            } else {
                width = floor(height * imageWHRatio)
                if width < 1 || width.isNaN {
                    width = viewW
                }
                frame.size.width = width
            }
        } else {
            frame.size.width = width
            
            let imageHWRatio = size.height / size.width
            let viewHWRatio = viewH / viewW
            
            if imageHWRatio > viewHWRatio {
                frame.size.height = floor(width * imageHWRatio)
            } else {
                var height = floor(width * imageHWRatio)
                if height < 1 || height.isNaN {
                    height = viewH
                }
                frame.size.height = height
            }
        }
        
        imageView.frame = frame
        
        if UIApplication.shared.zl.isLandscape {
            if frame.height < viewH {
                imageView.center = CGPoint(x: viewW / 2, y: viewH / 2)
            } else {
                imageView.frame = CGRect(origin: CGPoint(x: (viewW - frame.width) / 2, y: 0), size: frame.size)
            }
        } else {
            if frame.width < viewW || frame.height < viewH {
                imageView.center = CGPoint(x: viewW / 2, y: viewH / 2)
            }
        }
    }
    
    func animateImageFrame(convertTo view: UIView) -> CGRect {
        return .zero
    }
    
    @objc func longPressAction(_ ges: UILongPressGestureRecognizer) {
        if ges.state == .began {
            longPressBlock?()
        }
    }
    
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        currentImage != nil
    }
}

// MARK: local image preview cell

class ZLLocalImagePreviewCell: ZLPreviewBaseCell {
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        super.gestureRecognizerShouldBegin(gestureRecognizer)
            && (preview.shouldBeginImageGesture?(gestureRecognizer, preview.imageView) ?? true)
    }

    override var currentImage: UIImage? { preview.image }
    
    override var scrollView: UIScrollView? { preview.scrollView }
    
    lazy var preview: ZLPreviewView = {
        let view = ZLPreviewView()
        view.singleTapBlock = { [weak self] in
            self?.singleTapBlock?()
        }
        return view
    }()
    
    var image: UIImage? {
        didSet {
            preview.image = image
            preview.resetSubViewSize()
        }
    }
    
    deinit {
        zl_debugPrint("ZLLocalImagePreviewCell deinit")
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        preview.frame = bounds
    }
    
    private func setupUI() {
        contentView.addSubview(preview)
    }
    
    override func didEndDisplaying() {
        preview.scrollView.zoomScale = 1
    }
    
    override func animateImageFrame(convertTo view: UIView) -> CGRect {
        let rect = preview.scrollView.convert(preview.containerView.frame, to: self)
        return convert(rect, to: view)
    }
}

// MARK: net image preview cell

class ZLNetImagePreviewCell: ZLLocalImagePreviewCell {
    private lazy var progressView: ZLProgressView = {
        let view = ZLProgressView()
        view.isHidden = true
        return view
    }()
    
    var progress: CGFloat = 0 {
        didSet {
            progressView.progress = progress
            progressView.isHidden = progress >= 1
        }
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        contentView.addSubview(progressView)
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        
        bringSubviewToFront(progressView)
        progressView.frame = CGRect(x: bounds.width / 2 - 20, y: bounds.height / 2 - 20, width: 40, height: 40)
    }
    
    override func didEndDisplaying() {
        progressView.isHidden = true
        preview.scrollView.zoomScale = 1
    }
    
    override func animateImageFrame(convertTo view: UIView) -> CGRect {
        let rect = preview.scrollView.convert(preview.containerView.frame, to: self)
        return convert(rect, to: view)
    }
}

// MARK: static image preview cell

class ZLPhotoPreviewCell: ZLPreviewBaseCell {
    override var currentImage: UIImage? { preview.image }
    
    override var scrollView: UIScrollView? { preview.scrollView }
    
    private lazy var preview: ZLPreviewView = {
        let view = ZLPreviewView()
        view.singleTapBlock = { [weak self] in
            self?.singleTapBlock?()
        }
        return view
    }()
    
    var model: ZLPhotoModel! {
        didSet {
            preview.model = model
        }
    }
    
    deinit {
        zl_debugPrint("ZLPhotoPreviewCell deinit")
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        preview.frame = bounds
    }
    
    private func setupUI() {
        contentView.addSubview(preview)
    }
    
    override func didEndDisplaying() {
        preview.scrollView.zoomScale = 1
    }
    
    override func animateImageFrame(convertTo view: UIView) -> CGRect {
        let rect = preview.scrollView.convert(preview.containerView.frame, to: self)
        return convert(rect, to: view)
    }
}

// MARK: gif preview cell

class ZLGifPreviewCell: ZLPreviewBaseCell {
    override var currentImage: UIImage? { preview.image }
    
    override var scrollView: UIScrollView? { preview.scrollView }
    
    private lazy var preview: ZLPreviewView = {
        let view = ZLPreviewView()
        view.singleTapBlock = { [weak self] in
            self?.singleTapBlock?()
        }
        return view
    }()
    
    var model: ZLPhotoModel! {
        didSet {
            preview.model = model
        }
    }
    
    deinit {
        zl_debugPrint("ZLGifPreviewCell deinit")
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        preview.frame = bounds
    }
    
    private func setupUI() {
        contentView.addSubview(preview)
    }
    
    override func previewVCScroll() {
        preview.pauseGif()
    }
    
    func resumeGif() {
        preview.resumeGif()
    }
    
    func pauseGif() {
        preview.pauseGif()
    }
    
    /// gif图加载会导致主线程卡顿一下，所以放在willdisplay时候加载
    func loadGifWhenCellDisplaying() {
        preview.loadGifData()
    }
    
    override func didEndDisplaying() {
        preview.scrollView.zoomScale = 1
    }
    
    override func animateImageFrame(convertTo view: UIView) -> CGRect {
        let rect = preview.scrollView.convert(preview.containerView.frame, to: self)
        return convert(rect, to: view)
    }
}

// MARK: live photo preview cell

class ZLLivePhotoPreviewCell: ZLPreviewBaseCell {
    private lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }()
    
    private var imageRequestID = PHInvalidImageRequestID
    
    private var livePhotoRequestID = PHInvalidImageRequestID
    
    private var onFetchingLivePhoto = false
    
    private var fetchLivePhotoDone = false
    
    var model: ZLPhotoModel! {
        didSet {
            loadNormalImage()
        }
    }
    
    lazy var livePhotoView: PHLivePhotoView = {
        let view = PHLivePhotoView()
        view.contentMode = .scaleAspectFit
        view.playbackGestureRecognizer.isEnabled = false
        view.isMuted = false
        return view
    }()
    
    override var currentImage: UIImage? {
        return imageView.image
    }
    
    deinit {
        zl_debugPrint("ZLLivePhotoPewviewCell deinit")
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        livePhotoView.frame = bounds
        resizeImageView(imageView: imageView, asset: model.asset)
    }
    
    override func previewVCScroll() {
        livePhotoView.stopPlayback()
    }
    
    override func animateImageFrame(convertTo view: UIView) -> CGRect {
        return convert(imageView.frame, to: view)
    }
    
    override func didEndDisplaying() {
        PHImageManager.default().cancelImageRequest(livePhotoRequestID)
    }
    
    private func setupUI() {
        contentView.addSubview(livePhotoView)
        contentView.addSubview(imageView)
        
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(singleTapAction(_:)))
        singleTap.require(toFail: longGes)
        contentView.addGestureRecognizer(singleTap)
        
        contentView.addGestureRecognizer(longGes)
    }
    
    private func loadNormalImage() {
        if imageRequestID > PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(imageRequestID)
        }
        if livePhotoRequestID > PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(livePhotoRequestID)
        }
        onFetchingLivePhoto = false
        imageView.isHidden = false
        
        // livephoto 加载个较小的预览图即可
        var size = model.previewSize
        size.width /= 4
        size.height /= 4
        
        resizeImageView(imageView: imageView, asset: model.asset)
        imageRequestID = ZLPhotoManager.fetchImage(for: model.asset, size: size, completion: { [weak self] image, _ in
            self?.imageView.image = image
        })
    }
    
    private func startPlayLivePhoto() {
        imageView.isHidden = true
        livePhotoView.startPlayback(with: .full)
    }
    
    func loadLivePhotoData() {
        guard !onFetchingLivePhoto else {
            if fetchLivePhotoDone {
                startPlayLivePhoto()
            }
            return
        }
        onFetchingLivePhoto = true
        fetchLivePhotoDone = false
        
        livePhotoRequestID = ZLPhotoManager.fetchLivePhoto(for: model.asset, completion: { livePhoto, _, isDegraded in
            if !isDegraded {
                self.fetchLivePhotoDone = true
                self.livePhotoView.livePhoto = livePhoto
                self.startPlayLivePhoto()
            }
        })
    }
    
    @objc private func singleTapAction(_ tap: UITapGestureRecognizer) {
        singleTapBlock?()
    }
    
    override func longPressAction(_ ges: UILongPressGestureRecognizer) {
        if ges.state == .began {
            livePhotoView.startPlayback(with: .full)
        } else if ges.state == .cancelled || ges.state == .ended {
            livePhotoView.stopPlayback()
        }
    }
    
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }
}

// MARK: video preview cell

class ZLVideoPreviewCell: ZLPreviewBaseCell {
    private let audioSession = ZLPreviewAudioSession()
    override var currentImage: UIImage? {
        return imageView.image
    }
    
    private var player: AVPlayer?
    
    var playerView = UIView()
    
    var playerLayer: AVPlayerLayer?
    
    private lazy var progressView = ZLProgressView()
    
    lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.clipsToBounds = true
        view.contentMode = .scaleAspectFill
        return view
    }()
    
    private lazy var playBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(.zl.getImage("zl_playVideo"), for: .normal)
        btn.addTarget(self, action: #selector(playBtnClick), for: .touchUpInside)
        return btn
    }()
    
    lazy var singleTapGes: UITapGestureRecognizer = {
        let ges = UITapGestureRecognizer()
        ges.addTarget(self, action: #selector(playBtnClick))
        return ges
    }()
    
    private lazy var syncErrorLabel: UILabel = {
        let attStr = NSMutableAttributedString()
        let attach = NSTextAttachment()
        attach.image = .zl.getImage("zl_videoLoadFailed")
        attach.bounds = CGRect(x: 0, y: -10, width: 30, height: 30)
        attStr.append(NSAttributedString(attachment: attach))
        let errorText = NSAttributedString(
            string: localLanguageTextValue(.iCloudVideoLoadFaild),
            attributes: [
                NSAttributedString.Key.foregroundColor: UIColor.white,
                NSAttributedString.Key.font: UIFont.zl.font(ofSize: 12)
            ]
        )
        attStr.append(errorText)
        
        let label = UILabel()
        label.attributedText = attStr
        return label
    }()
    
    private var imageRequestID = PHInvalidImageRequestID
    
    private var videoRequestID = PHInvalidImageRequestID
    
    private var onFetchingVideo = false
    
    private var fetchVideoDone = false
    
    var isPlaying: Bool {
        if let player, player.rate != 0 {
            return true
        }
        return false
    }
    
    var model: ZLPhotoModel! {
        didSet {
            configureCell()
        }
    }
    
    deinit {
        cancelDownloadVideo()
        player?.pause()
        audioSession.deactivate()
        zl_debugPrint("ZLVideoPreviewCell deinit")
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        
        resizeImageView(imageView: imageView, asset: model.asset)
        playerView.frame = imageView.frame
        playerLayer?.frame = playerView.bounds
        let insets = deviceSafeAreaInsets()
        playBtn.frame = CGRect(origin: .zero, size: CGSize(width: 50, height: 50))
        playBtn.center = CGPoint(x: bounds.midX, y: bounds.midY)
        syncErrorLabel.frame = CGRect(x: 10, y: insets.top + 60, width: bounds.width - 20, height: 35)
        progressView.frame = CGRect(x: bounds.width / 2 - 30, y: bounds.height / 2 - 30, width: 60, height: 60)
    }
    
    override func previewVCScroll() {
        pausePlayer(seekToZero: false)
    }
    
    override func willDisplay() {
        fetchVideo()
    }
    
    override func didEndDisplaying() {
        pausePlayer(seekToZero: false)
        imageView.isHidden = false
        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: player?.currentItem)

        cancelDownloadVideo()
    }
    
    override func animateImageFrame(convertTo view: UIView) -> CGRect {
        return convert(imageView.frame, to: view)
    }
    
    private func setupUI() {
        contentView.addSubview(playerView)
        contentView.addSubview(imageView)
        contentView.addSubview(syncErrorLabel)
        contentView.addSubview(progressView)
        contentView.addSubview(playBtn)
        contentView.addGestureRecognizer(singleTapGes)
        
        NotificationCenter.default.addObserver(self, selector: #selector(appWillResignActive), name: UIApplication.willResignActiveNotification, object: nil)
    }
    
    private func configureCell() {
        pausePlayer(seekToZero: false)
        imageView.image = nil
        imageView.isHidden = false
        syncErrorLabel.isHidden = true
        playBtn.isEnabled = false
        player = nil
        if playerLayer?.superlayer != nil {
            playerLayer?.removeFromSuperlayer()
        }
        playerLayer = nil
        
        if imageRequestID > PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(imageRequestID)
        }
        if videoRequestID > PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(videoRequestID)
        }
        
        // 视频预览图尺寸
        var size = model.previewSize
        size.width /= 2
        size.height /= 2
        
        resizeImageView(imageView: imageView, asset: model.asset)
        imageRequestID = ZLPhotoManager.fetchImage(for: model.asset, size: size, completion: { image, _ in
            self.imageView.image = image
        })
    }
    
    private func fetchVideo() {
        videoRequestID = ZLPhotoManager.fetchVideo(for: model.asset, progress: { [weak self] progress, _, _, _ in
            self?.progressView.progress = progress
            zl_debugPrint("video progress \(progress)")
            if progress >= 1 {
                zl_debugPrint("video load finished")
                self?.progressView.isHidden = true
            } else {
                self?.progressView.isHidden = false
            }
        }, completion: { [weak self] item, info, isDegraded in
            let error = info?[PHImageErrorKey] as? Error
            let isFetchError = ZLPhotoManager.isFetchImageError(error)
            if isFetchError {
                self?.syncErrorLabel.isHidden = false
                self?.playBtn.setImage(nil, for: .normal)
            }
            if !isDegraded, item != nil {
                self?.fetchVideoDone = true
                self?.configurePlayerLayer(item!)
            }
        })
    }
    
    private func configurePlayerLayer(_ item: AVPlayerItem) {
        playBtn.setImage(.zl.getImage("zl_playVideo"), for: .normal)
        
        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: player?.currentItem)
        
        player = AVPlayer(playerItem: item)
        if playerLayer?.superlayer != nil {
            playerLayer?.removeFromSuperlayer()
            playerLayer = nil
        }
        playerLayer = AVPlayerLayer(player: player)
        playerLayer?.frame = playerView.bounds
        playerView.layer.insertSublayer(playerLayer!, at: 0)
        
        var observer: NSKeyValueObservation?
        observer = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            if observedItem.status == .readyToPlay {
                observer?.invalidate()
                observedItem.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                    self?.playBtn.isEnabled = true
                }
            }
        }
        
        NotificationCenter.default.addObserver(self, selector: #selector(playFinish), name: AVPlayerItem.didPlayToEndTimeNotification, object: player?.currentItem)
    }
    
    @objc private func playBtnClick() {
        let currentTime = player?.currentItem?.currentTime()
        let duration = player?.currentItem?.duration
        if !isPlaying, !audioSession.hasRequest {
            if currentTime?.value == duration?.value {
                player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            }
            guard let player else { return }
            audioSession.activate { [weak self, weak player] activated in
                guard let self, let player, self.player === player else { return }
                guard activated, window != nil,
                      UIApplication.shared.applicationState == .active else {
                    audioSession.deactivate()
                    return
                }
                imageView.isHidden = true
                player.play()
                playBtn.setImage(nil, for: .normal)
                singleTapBlock?()
            }
        } else {
            pausePlayer(seekToZero: false)
        }
    }
    
    @objc private func playFinish() {
        pausePlayer(seekToZero: true, ignorePlayStatus: true)
    }
    
    @objc private func appWillResignActive() {
        pausePlayer(seekToZero: false)
    }
    
    /// 暂停播放器
    /// - Parameters:
    ///   - seekToZero: 是否seek到0秒
    ///   - ignorePlayStatus: 是否忽略当前播放器播放状态（
    /// - Note: 由于`iOS16`后，收到`AVPlayerItem.didPlayToEndTimeNotification`通知后，`player`的`rate`值已经是`0`，所以会被`guard isPlaying else { return }`拦截。所以加了`ignorePlayStatus`参数
    private func pausePlayer(seekToZero: Bool, ignorePlayStatus: Bool = false) {
        guard isPlaying || audioSession.hasRequest || ignorePlayStatus else { return }
        
        player?.pause()
        audioSession.deactivate()
        
        if seekToZero {
            player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        
        playBtn.setImage(.zl.getImage("zl_playVideo"), for: .normal)
        singleTapBlock?()
    }
    
    private func cancelDownloadVideo() {
        PHImageManager.default().cancelImageRequest(videoRequestID)
        videoRequestID = PHInvalidImageRequestID
    }
}

// MARK: net video preview cell

class ZLNetVideoPreviewCell: ZLPreviewBaseCell {
    private let audioSession = ZLPreviewAudioSession()
    private var player: AVPlayer?
    private var itemStatusObservation: NSKeyValueObservation?
    private var timeObserver: Any?
    private var seekRevision = 0
    private var isScrubbing = false
    private var isSeeking = false
    private var targetSeekTime: CMTime?
    private var resumesAfterScrubbing = false

    var showsPlaybackControls = false {
        didSet {
            guard showsPlaybackControls != oldValue else { return }
            playBtn.isHidden = showsPlaybackControls
            if showsPlaybackControls {
                installPlaybackControls()
            } else {
                playbackControls.isHidden = true
                cancelScrubbing()
                stopObservingPlaybackTime()
            }
        }
    }

    var onScrubbingChanged: ((Bool) -> Void)?

    private lazy var playbackButton: UIButton = {
        let button = UIButton(type: .system)
        button.tintColor = .white
        button.setPreferredSymbolConfiguration(.init(pointSize: 18, weight: .semibold), forImageIn: .normal)
        button.addTarget(self, action: #selector(playBtnClick), for: .touchUpInside)
        return button
    }()

    private lazy var progressSlider: UISlider = {
        let slider = UISlider()
        slider.minimumTrackTintColor = .white
        slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.34)
        slider.accessibilityLabel = "播放进度"
        slider.addTarget(self, action: #selector(beginScrubbing), for: .touchDown)
        slider.addTarget(self, action: #selector(updateScrubbing), for: .valueChanged)
        slider.addTarget(self, action: #selector(endScrubbing), for: [.touchUpInside, .touchUpOutside])
        slider.addTarget(self, action: #selector(scrubbingTouchCancelled), for: .touchCancel)
        return slider
    }()

    private let playbackTimeLabel: UILabel = {
        let label = UILabel()
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        label.textAlignment = .right
        label.textColor = .white
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }()

    private lazy var playbackControls: UIStackView = {
        let bar = UIStackView(arrangedSubviews: [playbackButton, progressSlider, playbackTimeLabel])
        bar.alignment = .center
        bar.spacing = 10
        bar.layoutMargins = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 12)
        bar.isLayoutMarginsRelativeArrangement = true
        bar.backgroundColor = UIColor.black.withAlphaComponent(0.78)
        bar.layer.cornerRadius = 16
        return bar
    }()
    
    var playerLayer: AVPlayerLayer?
    
    var playerView = UIView()
    
    /// 承载用户设置的封面图
    lazy var coverImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()
    
    private lazy var playBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(.zl.getImage("zl_playVideo"), for: .normal)
        btn.addTarget(self, action: #selector(playBtnClick), for: .touchUpInside)
        return btn
    }()
    
    lazy var singleTapGes: UITapGestureRecognizer = {
        let ges = UITapGestureRecognizer()
        ges.addTarget(self, action: #selector(playBtnClick))
        return ges
    }()
    
    var isPlaying: Bool {
        if let player, player.rate != 0 {
            return true
        }
        return false
    }
    
    private var videoURLString = ""
    
    private var videoSizeCache: [String: CGSize] = [:]
    
    override var currentImage: UIImage? {
        guard let currentItem = player?.currentItem else { return nil }
                
        // 获取当前播放时间
        let currentTime = currentItem.currentTime()
        
        // 使用AVAssetImageGenerator来获取当前帧的图像
        let imageGenerator = AVAssetImageGenerator(asset: currentItem.asset)
        imageGenerator.appliesPreferredTrackTransform = true
        
        do {
            let cgImage = try imageGenerator.copyCGImage(at: currentTime, actualTime: nil)
            let image = UIImage(cgImage: cgImage)
            return image
        } catch {
            return nil
        }
    }
    
    deinit {
        if let timeObserver {
            player?.removeTimeObserver(timeObserver)
        }
        player?.pause()
        audioSession.deactivate()
        zl_debugPrint("ZLNetVideoPreviewCell deinit")
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        
        if let size = videoSizeCache[videoURLString] {
            let frame = calculateVideoFrame(forVideoSize: size)
            playerView.frame = frame
            playerLayer?.frame = CGRect(origin: .zero, size: frame.size)
        }
        
        playBtn.frame = CGRect(origin: .zero, size: CGSize(width: 50, height: 50))
        playBtn.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }
    
    override func didEndDisplaying() {
        cancelScrubbing()
        stopObservingPlaybackTime()
        pausePlayer(seekToZero: true, ignorePlayStatus: true)
        updatePlaybackControls(position: .zero)
    }
    
    override func animateImageFrame(convertTo view: UIView) -> CGRect {
        return convert(playerView.frame, to: view)
    }
    
    private func setupUI() {
        contentView.addSubview(playerView)
        contentView.addSubview(coverImageView)
        contentView.addSubview(playBtn)
        singleTapGes.delegate = self
        contentView.addGestureRecognizer(singleTapGes)
        
        NotificationCenter.default.addObserver(self, selector: #selector(appWillResignActive), name: UIApplication.willResignActiveNotification, object: nil)
    }
    
    @objc private func playBtnClick() {
        guard !showsPlaybackControls || (playBtn.isEnabled && !isScrubbing && !isSeeking) else { return }
        let currentTime = player?.currentItem?.currentTime()
        let duration = player?.currentItem?.duration
        if player?.rate == 0, !audioSession.hasRequest {
            if let currentTime, let duration, duration.seconds > 0, currentTime >= duration {
                player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            }
            
            guard let player else { return }
            audioSession.activate { [weak self, weak player] activated in
                guard let self, let player, self.player === player else { return }
                guard activated, window != nil,
                      UIApplication.shared.applicationState == .active else {
                    audioSession.deactivate()
                    updatePlaybackControls()
                    return
                }
                guard !isScrubbing, !isSeeking else { return }
                coverImageView.isHidden = true
                player.play()
                playBtn.setImage(nil, for: .normal)
                singleTapBlock?()
                updatePlaybackControls()
            }
            updatePlaybackControls()
        } else {
            pausePlayer(seekToZero: false)
        }
    }
    
    @objc private func playFinish() {
        guard !isScrubbing, !isSeeking else { return }
        coverImageView.isHidden = false
        pausePlayer(seekToZero: true, ignorePlayStatus: true)
        updatePlaybackControls(position: .zero)
    }
    
    @objc private func appWillResignActive() {
        cancelScrubbing()
        pausePlayer(seekToZero: false)
    }
    
    override func willDisplay() {
        coverImageView.isHidden = false
        observePlaybackTime()
        updatePlaybackControls()
    }
    
    override func previewVCScroll() {
        guard !isScrubbing else { return }
        cancelScrubbing()
        pausePlayer(seekToZero: false)
    }
    
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard showsPlaybackControls, let view = touch.view else { return true }
        return view !== playbackControls && !view.isDescendant(of: playbackControls)
    }

    func playbackControlsContain(_ point: CGPoint, from view: UIView) -> Bool {
        showsPlaybackControls && playbackControls.bounds.contains(playbackControls.convert(point, from: view))
    }

    private func installPlaybackControls() {
        playbackControls.isHidden = false
        guard playbackControls.superview == nil else { return }
        playbackControls.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(playbackControls)
        let safeArea = contentView.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            playbackControls.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 16),
            playbackControls.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor, constant: -16),
            playbackControls.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor, constant: -16),
            playbackButton.widthAnchor.constraint(equalToConstant: 44),
            playbackButton.heightAnchor.constraint(equalToConstant: 48)
        ])
    }

    private func observePlaybackTime() {
        guard showsPlaybackControls, timeObserver == nil, let player else { return }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
        ) { [weak self, weak player] time in
            guard let self, let player, self.player === player else { return }
            updatePlaybackControls(position: time)
        }
    }

    private func stopObservingPlaybackTime() {
        if let timeObserver {
            player?.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
    }

    private var playableDuration: Double {
        guard let item = player?.currentItem, item.status == .readyToPlay,
              item.duration.seconds.isFinite, item.duration.seconds > 0 else { return 0 }
        return item.duration.seconds
    }

    private func updatePlaybackControls(position: CMTime? = nil) {
        guard showsPlaybackControls else { return }
        let wantsPlayback = isPlaying || audioSession.hasRequest
        playbackButton.setImage(UIImage(systemName: wantsPlayback ? "pause.fill" : "play.fill"), for: .normal)
        playbackButton.accessibilityLabel = wantsPlayback ? "暂停" : "播放"
        playbackButton.isEnabled = playBtn.isEnabled && !isScrubbing && !isSeeking
        let duration = playableDuration
        progressSlider.isEnabled = playBtn.isEnabled && duration > 0
        guard !isScrubbing, !isSeeking else { return }
        progressSlider.maximumValue = duration > 0 ? Float(duration) : 1
        let seconds = (position ?? player?.currentTime() ?? .zero).seconds
        progressSlider.value = Float(seconds.isFinite ? max(0, min(seconds, duration)) : 0)
        showPlaybackTime()
    }

    private func showPlaybackTime() {
        playbackTimeLabel.text = "\(timestamp(Double(progressSlider.value))) / \(timestamp(playableDuration))"
    }

    private func timestamp(_ seconds: Double) -> String {
        let elapsed = Int(seconds)
        if elapsed >= 3600 {
            return String(format: "%d:%02d:%02d", elapsed / 3600, elapsed / 60 % 60, elapsed % 60)
        }
        return String(format: "%d:%02d", elapsed / 60, elapsed % 60)
    }

    @objc private func beginScrubbing() {
        guard let player, playableDuration > 0 else { return }
        resumesAfterScrubbing = resumesAfterScrubbing || isPlaying || audioSession.hasRequest
        isScrubbing = true
        player.pause()
        onScrubbingChanged?(true)
        updatePlaybackControls()
    }

    @objc private func updateScrubbing() {
        showPlaybackTime()
        requestSeek(to: progressSlider.value)
    }

    @objc private func endScrubbing() {
        guard isScrubbing else { return }
        isScrubbing = false
        onScrubbingChanged?(false)
        requestSeek(to: progressSlider.value)
    }

    @objc private func scrubbingTouchCancelled() {
        let shouldResume = resumesAfterScrubbing
        cancelScrubbing()
        if shouldResume { resumePlaybackIfActive() }
    }

    private func cancelScrubbing() {
        if isSeeking {
            seekRevision += 1
            player?.currentItem?.cancelPendingSeeks()
        }
        isSeeking = false
        targetSeekTime = nil
        resumesAfterScrubbing = false
        if isScrubbing {
            isScrubbing = false
            onScrubbingChanged?(false)
        }
        updatePlaybackControls()
    }

    private func requestSeek(to value: Float) {
        guard let player, let item = player.currentItem, playableDuration > 0 else {
            cancelScrubbing()
            return
        }
        let seconds = min(max(0, Double(value)), playableDuration)
        let time = value >= progressSlider.maximumValue
            ? item.duration
            : CMTime(seconds: seconds, preferredTimescale: 600)
        targetSeekTime = time
        // Wait for the current frame to finish seeking and keep just the newest slider position.
        guard !isSeeking else { return }
        if player.currentTime() == time {
            finishSeek()
        } else {
            seek(player, to: time)
        }
    }

    private func seek(_ player: AVPlayer, to time: CMTime) {
        isSeeking = true
        updatePlaybackControls()
        let revision = seekRevision
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak player] finished in
            ZLMainAsync {
                guard let self, let player, self.player === player, self.seekRevision == revision else { return }
                if finished {
                    self.coverImageView.isHidden = true
                }
                if let latest = self.targetSeekTime, latest != time, self.playableDuration > 0 {
                    self.seek(player, to: latest)
                } else {
                    self.finishSeek()
                }
            }
        }
    }

    private func finishSeek() {
        isSeeking = false
        targetSeekTime = nil
        if !isScrubbing, resumesAfterScrubbing {
            resumesAfterScrubbing = false
            resumePlaybackIfActive()
        }
        updatePlaybackControls()
    }

    private func resumePlaybackIfActive() {
        guard audioSession.hasRequest, UIApplication.shared.applicationState == .active, window != nil else { return }
        player?.play()
    }

    /// 暂停播放器
    /// - Parameters:
    ///   - seekToZero: 是否seek到0秒
    ///   - ignorePlayStatus: 是否忽略当前播放器播放状态（
    /// - Note: 由于`iOS16`后，收到`AVPlayerItem.didPlayToEndTimeNotification`通知后，`player`的`rate`值已经是`0`，所以会被`guard isPlaying else { return }`拦截。所以加了`ignorePlayStatus`参数
    private func pausePlayer(seekToZero: Bool, ignorePlayStatus: Bool = false) {
        guard isPlaying || audioSession.hasRequest || ignorePlayStatus else { return }
        
        player?.pause()
        audioSession.deactivate()
        if seekToZero {
            player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        
        playBtn.setImage(.zl.getImage("zl_playVideo"), for: .normal)
        singleTapBlock?()
        updatePlaybackControls()
    }
    
    func configureCell(videoURL: URL, httpHeader: [String: Any]?, coverImageBlock: (() -> (image: UIImage?, size: CGSize?))?) {
        pausePlayer(seekToZero: false)
        cancelScrubbing()
        stopObservingPlaybackTime()
        itemStatusObservation?.invalidate()
        if let previous = player?.currentItem {
            NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: previous)
        }
        videoURLString = videoURL.absoluteString
        player = nil
        playerLayer?.removeFromSuperlayer()
        playerLayer = nil
        playBtn.isEnabled = false
        
        let blockValue = coverImageBlock?()
        if let size = blockValue?.size {
            videoSizeCache[videoURL.absoluteString] = size
        }
        coverImageView.frame = .zero
        coverImageView.image = blockValue?.image
        
        var options: [String: Any] = [:]
        options["AVURLAssetHTTPHeaderFieldsKey"] = httpHeader
        let asset = AVURLAsset(url: videoURL, options: options)
        let item = AVPlayerItem(asset: asset)
        player = AVPlayer(playerItem: item)
        playerLayer = AVPlayerLayer(player: player)
        playerLayer?.videoGravity = .resizeAspect
        playerView.frame = bounds
        playerLayer?.frame = bounds
        calculatePlayerFrame(for: item) { [weak self] rect in
            guard let self, self.player?.currentItem === item else { return }
            self.playerView.frame = rect
            self.coverImageView.frame = rect
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.playerLayer?.frame = CGRect(origin: .zero, size: rect.size)
            CATransaction.commit()
        }
        playerView.layer.insertSublayer(playerLayer!, at: 0)
        
        itemStatusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            ZLMainAsync {
                guard let self, self.player?.currentItem === observedItem else { return }
                self.playBtn.isEnabled = observedItem.status == .readyToPlay
                self.updatePlaybackControls()
            }
        }
        updatePlaybackControls()
        
        NotificationCenter.default.addObserver(self, selector: #selector(playFinish), name: AVPlayerItem.didPlayToEndTimeNotification, object: player?.currentItem)
    }
    
    private func calculatePlayerFrame(for item: AVPlayerItem, completion: ((CGRect) -> Void)?) {
        if let size = videoSizeCache[videoURLString] {
            completion?(calculateVideoFrame(forVideoSize: size))
            return
        }
        
        guard item.asset is AVURLAsset else {
            completion?(self.bounds)
            return
        }
        
        item.asset.loadValuesAsynchronously(forKeys: ["tracks"]) {
            let status = item.asset.statusOfValue(forKey: "tracks", error: nil)
            guard status == .loaded else {
                ZLMainAsync {
                    completion?(self.bounds)
                }
                return
            }
            
            let videoTracks = item.asset.tracks(withMediaType: .video)
            
            if let videoTrack = videoTracks.first {
                let size = self.correctVideoSize(for: videoTrack)
                self.videoSizeCache[self.videoURLString] = size
                
                ZLMainAsync {
                    completion?(self.calculateVideoFrame(forVideoSize: size))
                }
            } else {
                ZLMainAsync {
                    completion?(self.bounds)
                }
            }
        }
    }
    
    /// 计算视频实际宽高
    private func correctVideoSize(for track: AVAssetTrack) -> CGSize {
        let size = track.naturalSize
        let transform = track.preferredTransform
        
        // 获取视频的旋转角度
        let angle = atan2(transform.b, transform.a) * (180 / .pi)
        if angle == 90 || angle == -90 {
            // 竖屏视频（宽高需要对调）
            return CGSize(width: abs(size.height), height: abs(size.width))
        } else {
            // 横屏视频（宽高不变）
            return CGSize(width: abs(size.width), height: abs(size.height))
        }
    }
    
    private func calculateVideoFrame(forVideoSize size: CGSize) -> CGRect {
        let cellWidth = zl.width
        let cellHeight = zl.height
        
        let videoWHRatio = size.width / size.height
        let cellWHRatio = cellWidth / cellHeight
        
        let videoRect: CGRect
        if videoWHRatio > cellWHRatio {
            let videoH = cellWidth / videoWHRatio
            videoRect = CGRect(x: 0, y: (cellHeight - videoH) / 2, width: cellWidth, height: videoH)
        } else {
            let videoW = cellHeight * videoWHRatio
            videoRect = CGRect(x: (cellWidth - videoW) / 2, y: 0, width: videoW, height: cellHeight)
        }
        
        return videoRect
    }
}

// MARK: class ZLPreviewView

class ZLPreviewView: UIView, UIGestureRecognizerDelegate {
    var shouldBeginImageGesture: ((UIGestureRecognizer, UIImageView) -> Bool)?

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        shouldBeginImageGesture?(gestureRecognizer, imageView) ?? true
    }

    private static let defaultMaxZoomScale: CGFloat = 3
    
    private lazy var progressView = ZLProgressView()
    
    private var imageRequestID = PHInvalidImageRequestID
    
    private var gifImageRequestID = PHInvalidImageRequestID
    
    private var imageIdentifier = ""
    
    private var onFetchingGif = false
    
    private var fetchGifDone = false
    
    lazy var scrollView: UIScrollView = {
        let view = UIScrollView()
        view.maximumZoomScale = ZLPreviewView.defaultMaxZoomScale
        view.minimumZoomScale = 1
        view.isMultipleTouchEnabled = true
        view.delegate = self
        view.showsHorizontalScrollIndicator = false
        view.showsVerticalScrollIndicator = false
        view.delaysContentTouches = false
        return view
    }()
    
    lazy var containerView = UIView()
    
    lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()
    
    var image: UIImage? {
        get {
            return imageView.image
        }
        set {
            imageView.image = newValue
        }
    }
    
    var singleTapBlock: (() -> Void)?
    
    var doubleTapBlock: (() -> Void)?
    
    var model: ZLPhotoModel! {
        didSet {
            self.configureView()
        }
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        progressView.frame = CGRect(x: bounds.width / 2 - 20, y: bounds.height / 2 - 20, width: 40, height: 40)
        scrollView.zoomScale = 1
        resetSubViewSize()
    }
    
    private func setupUI() {
        addSubview(scrollView)
        scrollView.addSubview(containerView)
        containerView.addSubview(imageView)
        addSubview(progressView)
        
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(singleTapAction(_:)))
        singleTap.delegate = self
        scrollView.addGestureRecognizer(singleTap)
        
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapAction(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = self
        scrollView.addGestureRecognizer(doubleTap)
        
        singleTap.require(toFail: doubleTap)
    }
    
    @objc private func singleTapAction(_ tap: UITapGestureRecognizer) {
        singleTapBlock?()
    }
    
    @objc private func doubleTapAction(_ tap: UITapGestureRecognizer) {
        let scale = scrollView.zoomScale != scrollView.minimumZoomScale ? 1 : scrollView.maximumZoomScale
        let tapPoint = tap.location(in: scrollView)
        var rect = CGRect.zero
        rect.size.width = scrollView.frame.width / scale
        rect.size.height = scrollView.frame.height / scale
        rect.origin.x = tapPoint.x - (rect.size.width / 2)
        rect.origin.y = tapPoint.y - (rect.size.height / 2)
        scrollView.zoom(to: rect, animated: true)
    }
    
    private func configureView() {
        if imageRequestID > PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(imageRequestID)
        }
        if gifImageRequestID > PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(gifImageRequestID)
        }
        
        scrollView.zoomScale = 1
        imageIdentifier = model.ident
        
        if ZLPhotoConfiguration.default().allowSelectGif, model.type == .gif {
            loadGifFirstFrame()
        } else {
            loadPhoto()
        }
    }
    
    private func requestPhotoSize(gif: Bool) -> CGSize {
        // gif 情况下优先加载一个小的缩略图
        var size = model.previewSize
        if gif {
            size.width /= 2
            size.height /= 2
        }
        return size
    }
    
    private func loadPhoto() {
        if let editImage = model.editImage {
            imageView.image = editImage
            resetSubViewSize()
        } else {
            imageRequestID = ZLPhotoManager.fetchImage(for: model.asset, size: requestPhotoSize(gif: false), progress: { [weak self] progress, _, _, _ in
                self?.progressView.progress = progress
                if progress >= 1 {
                    self?.progressView.isHidden = true
                } else {
                    self?.progressView.isHidden = false
                }
            }, completion: { [weak self] image, isDegraded in
                guard self?.imageIdentifier == self?.model.ident else {
                    return
                }
                self?.imageView.image = image
                self?.resetSubViewSize()
                if !isDegraded {
                    self?.progressView.isHidden = true
                    self?.imageRequestID = PHInvalidImageRequestID
                }
            })
        }
    }
    
    private func loadGifFirstFrame() {
        onFetchingGif = false
        fetchGifDone = false
        
        if ZLPhotoConfiguration.default().gifPlayBlock != nil {
            imageView.subviews.forEach { $0.removeFromSuperview() }
        }
        
        imageRequestID = ZLPhotoManager.fetchImage(for: model.asset, size: requestPhotoSize(gif: true), completion: { [weak self] image, _ in
            guard self?.imageIdentifier == self?.model.ident else {
                return
            }
            if self?.fetchGifDone == false {
                self?.imageView.image = image
                self?.resetSubViewSize()
            }
        })
    }
    
    func loadGifData() {
        guard !onFetchingGif else {
            if fetchGifDone {
                resumeGif()
            }
            return
        }
        onFetchingGif = true
        fetchGifDone = false
        imageView.layer.speed = 1
        imageView.layer.timeOffset = 0
        imageView.layer.beginTime = 0
        gifImageRequestID = ZLPhotoManager.fetchOriginalImageData(for: model.asset, progress: { [weak self] progress, _, _, _ in
            self?.progressView.progress = progress
            if progress >= 1 {
                self?.progressView.isHidden = true
            } else {
                self?.progressView.isHidden = false
            }
        }, completion: { [weak self] data, info, isDegraded in
            guard let `self` = self else { return }
            guard self.imageIdentifier == self.model.ident else {
                return
            }
            
            if !isDegraded {
                self.fetchGifDone = true
                if let gifPlayBlock = ZLPhotoConfiguration.default().gifPlayBlock {
                    gifPlayBlock(self.imageView, data, self.model.asset, info)
                } else {
                    self.imageView.image = UIImage.zl.animateGifImage(data: data)
                }
                
                self.resetSubViewSize()
            }
        })
    }
    
    func resetSubViewSize() {
        let size: CGSize
        if let model {
            if let ei = model.editImage {
                size = ei.size
            } else {
                size = CGSize(width: model.asset.pixelWidth, height: model.asset.pixelHeight)
            }
        } else {
            size = imageView.image?.size ?? bounds.size
        }
        
        var frame: CGRect = .zero
        
        let viewW = bounds.width
        let viewH = bounds.height
        
        var width = viewW
        
        if UIApplication.shared.zl.isLandscape {
            let height = viewH
            frame.size.height = height
            
            let imageWHRatio = size.width / size.height
            let viewWHRatio = viewW / viewH
            
            if imageWHRatio > viewWHRatio {
                frame.size.width = floor(height * imageWHRatio)
                if frame.size.width > viewW {
                    // 宽图
                    frame.size.width = viewW
                    frame.size.height = viewW / imageWHRatio
                }
            } else {
                width = floor(height * imageWHRatio)
                if width < 1 || width.isNaN {
                    width = viewW
                }
                frame.size.width = width
            }
        } else {
            frame.size.width = width
            
            let imageHWRatio = size.height / size.width
            let viewHWRatio = viewH / viewW
            
            if imageHWRatio > viewHWRatio {
                // 长图
                frame.size.width = min(size.width, viewW)
                frame.size.height = floor(frame.size.width * imageHWRatio)
            } else {
                var height = floor(frame.size.width * imageHWRatio)
                if height < 1 || height.isNaN {
                    height = viewH
                }
                frame.size.height = height
            }
        }
        
        // 优化 scroll view zoom scale
        if frame.width < frame.height {
            scrollView.maximumZoomScale = max(ZLPreviewView.defaultMaxZoomScale, viewW / frame.width)
        } else {
            scrollView.maximumZoomScale = max(ZLPreviewView.defaultMaxZoomScale, viewH / frame.height)
        }
        
        containerView.frame = frame
        
        var contenSize: CGSize = .zero
        if UIApplication.shared.zl.isLandscape {
            contenSize = CGSize(width: width, height: max(viewH, frame.height))
            if frame.height < viewH {
                containerView.center = CGPoint(x: viewW / 2, y: viewH / 2)
            } else {
                containerView.frame = CGRect(origin: CGPoint(x: (viewW - frame.width) / 2, y: 0), size: frame.size)
            }
        } else {
            contenSize = frame.size
            if frame.height < viewH {
                containerView.center = CGPoint(x: viewW / 2, y: viewH / 2)
            } else {
                containerView.frame = CGRect(origin: CGPoint(x: (viewW - frame.width) / 2, y: 0), size: frame.size)
            }
        }
        
        ZLMainAsync(after: 0.01) {
            self.scrollView.contentSize = contenSize
            self.imageView.frame = self.containerView.bounds
            self.scrollView.contentOffset = .zero
        }
    }
    
    func resumeGif() {
        guard let m = model else { return }
        guard ZLPhotoConfiguration.default().allowSelectGif, m.type == .gif else { return }
        
        let config = ZLPhotoConfiguration.default()
        
        if config.gifPlayBlock != nil, let resumeGIFBlock = config.resumeGIFBlock {
            resumeGIFBlock(imageView)
            return
        }
        
        guard imageView.layer.speed != 1 else { return }
        
        let pauseTime = imageView.layer.timeOffset
        imageView.layer.speed = 1
        imageView.layer.timeOffset = 0
        imageView.layer.beginTime = 0
        let timeSincePause = imageView.layer.convertTime(CACurrentMediaTime(), from: nil) - pauseTime
        imageView.layer.beginTime = timeSincePause
    }
    
    func pauseGif() {
        guard let m = model else { return }
        guard ZLPhotoConfiguration.default().allowSelectGif, m.type == .gif else { return }
        
        let config = ZLPhotoConfiguration.default()
        
        if config.gifPlayBlock != nil, let pauseGIFBlock = config.pauseGIFBlock {
            pauseGIFBlock(imageView)
            return
        }
        
        guard imageView.layer.speed != 0 else { return }
        
        let pauseTime = imageView.layer.convertTime(CACurrentMediaTime(), from: nil)
        imageView.layer.speed = 0
        imageView.layer.timeOffset = pauseTime
    }
}

extension ZLPreviewView: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return containerView
    }
    
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let offsetX = (scrollView.frame.width > scrollView.contentSize.width) ? (scrollView.frame.width - scrollView.contentSize.width) * 0.5 : 0
        let offsetY = (scrollView.frame.height > scrollView.contentSize.height) ? (scrollView.frame.height - scrollView.contentSize.height) * 0.5 : 0
        containerView.center = CGPoint(x: scrollView.contentSize.width * 0.5 + offsetX, y: scrollView.contentSize.height * 0.5 + offsetY)
    }
    
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        resumeGif()
    }
}
