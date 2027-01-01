import UIKit
import SwiftUI

class PlaylistHeaderViewCell: ThemeableCell {
    static let reuseIdentifier = "PlaylistHeaderViewCellIdentifier"
    static let minimumHeight: CGFloat = 335

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        accessoryType = .none
        selectionStyle = .none

        setClearBackground()
    }

    @MainActor required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        setClearBackground()
    }

    override func setSelected(_ selected: Bool, animated: Bool) {
        setClearBackground()
    }

    func configure(viewModel: PlaylistDetailViewModel) {
        contentConfiguration = UIHostingConfiguration {
            PlaylistHeaderView(viewModel: viewModel)
                .environmentObject(Theme.shared)
                .frame(maxWidth: .infinity, minHeight: Self.minimumHeight, alignment: .leading)
        }
        .margins(.horizontal, 0)
        .margins(.vertical, 0)
        .background(.clear)
    }

    private func setClearBackground() {
        backgroundColor = .clear
        contentView.backgroundColor = .clear
    }
}
