import PocketCastsDataModel
import PocketCastsUtils
import UIKit
import Kingfisher

class PodcastImageView: UIView {
    private var shadowView: UIView?
    var imageView: UIImageView?

    override init(frame: CGRect) {
        super.init(frame: frame)

        setupView()
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)

        setupView()
    }

    func setPodcast(uuid: String, size: PodcastThumbnailSize) {
        guard let imageView else { return }
        ImageManager.shared.loadImage(podcastUuid: uuid, imageView: imageView, size: size, showPlaceHolder: true)
        adjustForSize(size)
    }

    func setImageManually(image: UIImage?, size: PodcastThumbnailSize) {
        imageView?.kf.cancelDownloadTask()
        imageView?.image = image
        adjustForSize(size)
    }

    func setUserEpisode(uuid: String, size: PodcastThumbnailSize) {
        guard let imageView else { return }

        ImageManager.shared.loadUserEpisodeImage(uuid: uuid, imageView: imageView, size: size, completionHandler: nil)
        adjustForSize(size)
    }

    func setBaseEpisode(episode: BaseEpisode, size: PodcastThumbnailSize) {
        guard let imageView else { return }

        ImageManager.shared.loadImage(episode: episode, imageView: imageView, size: size)
        adjustForSize(size)
    }

    func setEpisodeArtwork(url: URL, size: PodcastThumbnailSize) {
        guard let imageView else { return }
        adjustForSize(size)

        imageView.kf.setImage(with: url, options: [
            .processor(DefaultImageProcessor.default),
            .imageModifier(PaperArtworkModifier()),
            .transition(.fade(Constants.Animation.defaultAnimationTime))
        ])
    }

    func setPlaceholder(size: PodcastThumbnailSize) {
        imageView?.kf.cancelDownloadTask()
        imageView?.image = ImageManager.shared.placeHolderImage(size)
        adjustForSize(size)
    }

    func setTransparentNoArtwork(size: PodcastThumbnailSize) {
        imageView?.kf.cancelDownloadTask()
        imageView?.image = nil
        imageView?.backgroundColor = UIColor.black.withAlphaComponent(0.1)
        adjustForSize(size)
    }

    func adjustForSize(_ size: PodcastThumbnailSize) {
        switch size {
        case .page:
            shadowView?.layer.shadowColor = UIColor.black.cgColor
            shadowView?.layer.shadowOffset = CGSize(width: 0, height: 1)
            shadowView?.layer.shadowOpacity = 0.1
            shadowView?.layer.shadowRadius = 8
            shadowView?.layer.cornerRadius = Theme.shared.artworkCornerRadius(8)

            imageView?.layer.cornerRadius = Theme.shared.artworkCornerRadius(8)
        case .detail:
            shadowView?.layer.shadowColor = UIColor.black.withAlphaComponent(0.2).cgColor
            shadowView?.layer.shadowOffset = CGSize(width: 0, height: 2)
            shadowView?.layer.shadowOpacity = 1
            shadowView?.layer.shadowRadius = 10
            shadowView?.layer.cornerRadius = Theme.shared.artworkCornerRadius(8)

            imageView?.layer.cornerRadius = Theme.shared.artworkCornerRadius(8)
        default:
            shadowView?.layer.shadowColor = UIColor.black.cgColor
            shadowView?.layer.shadowOffset = CGSize(width: 0, height: 1)
            shadowView?.layer.shadowOpacity = 0.1
            shadowView?.layer.shadowRadius = 2
            // Softer than 4, but short of the badges many shows print in the corners
            let radius: CGFloat = Theme.shared.usesSoftStyle ? 10 : 4
            shadowView?.layer.cornerRadius = radius

            imageView?.layer.cornerRadius = radius
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let shadowView else { return }

        // the code below updates the shadow path when the view changes size. Two things to note:
        // 1. You can't not set a path. It's good for performance but also because shadowView is transparent it won't draw a shadow unless you tell it where
        // 2. The code below looks for a running animation on this view and applies the same properties to make the shadow move at the same time
        if let animation = layer.animation(forKey: "position") {
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                guard let self else { return }

                shadowView.layer.shadowPath = shadowPath(for: self.bounds)
            }

            let pathAnimation = CABasicAnimation(keyPath: "shadowPath")
            pathAnimation.duration = animation.duration
            pathAnimation.toValue = shadowPath(for: bounds)
            pathAnimation.isRemovedOnCompletion = false
            pathAnimation.timingFunction = animation.timingFunction
            pathAnimation.fillMode = CAMediaTimingFillMode.forwards
            shadowView.layer.add(pathAnimation, forKey: "shadowPath")

            CATransaction.commit()
        } else {
            shadowView.layer.shadowPath = shadowPath(for: bounds)
        }
    }

    private func shadowPath(for rect: CGRect) -> CGPath {
        let radius = Theme.shared.usesSoftStyle ? shadowView?.layer.cornerRadius ?? 0 : 0
        return UIBezierPath(roundedRect: rect, cornerRadius: radius).cgPath
    }

    func clearArtwork() {
        imageView?.image = ImageManager.shared.placeHolderImage(.list)
    }

    private func setupView() {
        backgroundColor = UIColor.clear

        shadowView = UIView(frame: bounds)
        if let shadowView {
            shadowView.backgroundColor = UIColor.clear
            shadowView.clipsToBounds = false

            addSubview(shadowView)
            shadowView.anchorToAllSidesOf(view: self)
        }

        imageView = UIImageView(frame: bounds)
        if let imageView {
            imageView.backgroundColor = UIColor.clear
            imageView.clipsToBounds = true
            imageView.contentMode = .scaleAspectFill

            addSubview(imageView)
            imageView.anchorToAllSidesOf(view: self)
        }
    }
}
