import PocketCastsUtils
import UIKit

class DownloadedFilesViewController: PCViewController, UITableViewDelegate, UITableViewDataSource {
    private let switchCellId = "SwitchCell"
    private let checkboxCellId = "CheckboxSubtitleCellId"
    private let statsCellId = "StatsCell"
    private let buttonCellId = "ButtonCell"

    private var deleteUnplayed = false
    private var deletePlayed = true
    private var deleteInProgress = true
    private var includeStarred = true

    private var unplayedSize = 0 as UInt64
    private var playedSize = 0 as UInt64
    private var inProgressSize = 0 as UInt64
    private var tmpFilesSize = 0 as UInt64

    @IBOutlet var settingsTable: UITableView! {
        didSet {
            settingsTable.register(UINib(nibName: "SwitchCell", bundle: nil), forCellReuseIdentifier: switchCellId)
            settingsTable.register(UINib(nibName: "CheckboxSubtitleCell", bundle: nil), forCellReuseIdentifier: checkboxCellId)
            settingsTable.register(UINib(nibName: "StatsCell", bundle: nil), forCellReuseIdentifier: statsCellId)
            settingsTable.register(UINib(nibName: "DestructiveButtonCell", bundle: nil), forCellReuseIdentifier: buttonCellId)

            settingsTable.rowHeight = UITableView.automaticDimension
            settingsTable.estimatedRowHeight = UITableView.automaticDimension
            settingsTable.estimatedSectionHeaderHeight = UITableView.automaticDimension
            settingsTable.sectionHeaderHeight = UITableView.automaticDimension
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L10n.downloadedFiles
        insetAdjuster.setupInsetAdjustmentsForMiniPlayer(scrollView: settingsTable)
        // load the last used values for cleanup
        deleteUnplayed = UserDefaults.standard.bool(forKey: Constants.UserDefaults.cleanupUnplayed)
        deletePlayed = UserDefaults.standard.bool(forKey: Constants.UserDefaults.cleanupPlayed)
        deleteInProgress = UserDefaults.standard.bool(forKey: Constants.UserDefaults.cleanupInProgress)
        includeStarred = UserDefaults.standard.bool(forKey: Constants.UserDefaults.cleanupStarred)

        reloadFileSizes()

        Analytics.track(.downloadsCleanUpShown)
    }

    // MARK: - UITableView Methods

    func numberOfSections(in tableView: UITableView) -> Int {
        4
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? 3 : 1
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch indexPath.section {
        case 0:
            let cell = tableView.dequeueReusableCell(withIdentifier: checkboxCellId, for: indexPath) as! CheckboxSubtitleCell

            switch indexPath.row {
            case 0:
                cell.titleLabel.text = L10n.statusUnplayed
                cell.setSelectedState(deleteUnplayed)
                cell.selectButton.removeTarget(self, action: #selector(DownloadedFilesViewController.unplayedToggled(_:)), for: .touchUpInside)
                cell.selectButton.addTarget(self, action: #selector(DownloadedFilesViewController.unplayedToggled(_:)), for: .touchUpInside)

                let sizeAsStr = SizeFormatter.shared.noDecimalFormat(bytes: Int64(unplayedSize))
                cell.subtitleLabel.text = sizeAsStr.isEmpty ? SizeFormatter.shared.placeholder : sizeAsStr
            case 1:
                cell.titleLabel.text = L10n.inProgress
                cell.setSelectedState(deleteInProgress)
                cell.selectButton.removeTarget(self, action: #selector(DownloadedFilesViewController.inProgressToggled(_:)), for: .touchUpInside)
                cell.selectButton.addTarget(self, action: #selector(DownloadedFilesViewController.inProgressToggled(_:)), for: .touchUpInside)

                let sizeAsStr = SizeFormatter.shared.noDecimalFormat(bytes: Int64(inProgressSize))
                cell.subtitleLabel.text = sizeAsStr.isEmpty ? SizeFormatter.shared.placeholder : sizeAsStr
            case 2:
                cell.titleLabel.text = L10n.statusPlayed
                cell.setSelectedState(deletePlayed)
                cell.selectButton.removeTarget(self, action: #selector(DownloadedFilesViewController.playedToggled(_:)), for: .touchUpInside)
                cell.selectButton.addTarget(self, action: #selector(DownloadedFilesViewController.playedToggled(_:)), for: .touchUpInside)

                let sizeAsStr = SizeFormatter.shared.noDecimalFormat(bytes: Int64(playedSize))
                cell.subtitleLabel.text = sizeAsStr.isEmpty ? SizeFormatter.shared.placeholder : sizeAsStr
            default:
                break
            }
            return cell
        case 1:
            let cell = tableView.dequeueReusableCell(withIdentifier: switchCellId, for: indexPath) as! SwitchCell
            cell.cellLabel.text = L10n.settingsStorageDownloadsStarred
            cell.cellSwitch.isOn = includeStarred
            cell.cellSwitch.removeTarget(self, action: #selector(DownloadedFilesViewController.starredToggled(_:)), for: .touchUpInside)
            cell.cellSwitch.addTarget(self, action: #selector(DownloadedFilesViewController.starredToggled(_:)), for: .touchUpInside)
            return cell
        case 2:
            let cell = tableView.dequeueReusableCell(withIdentifier: statsCellId, for: indexPath) as! StatsCell

            cell.statName.text = L10n.statsTotal
            cell.hideIcon()

            let total = totalDeleteSize()
            let sizeAsStr = SizeFormatter.shared.noDecimalFormat(bytes: Int64(total))
            cell.statValue.text = sizeAsStr.isEmpty ? SizeFormatter.shared.placeholder : sizeAsStr
            return cell
        case 3:
            let cell = tableView.dequeueReusableCell(withIdentifier: buttonCellId, for: indexPath) as! DestructiveButtonCell
            cell.buttonTitle.text = L10n.cleanUp
            cell.buttonTitle.textColor = canDeleteAnything() ? UIColor(hex: "#FC0000") : UIColor(hex: "#C8C8C8")

            return cell
        default:
            return UITableViewCell()
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        if indexPath.section == 3, canDeleteAnything() {
            confirmCleanup()
        }
    }

    // MARK: - Switch Actions

    @objc private func unplayedToggled(_ sender: UIButton) {
        deleteUnplayed = !deleteUnplayed
        settingsTable.reloadData()
    }

    @objc private func playedToggled(_ sender: UIButton) {
        deletePlayed = !deletePlayed
        settingsTable.reloadData()
    }

    @objc private func inProgressToggled(_ sender: UIButton) {
        deleteInProgress = !deleteInProgress
        settingsTable.reloadData()
    }

    @objc private func starredToggled(_ sender: UIButton) {
        includeStarred = !includeStarred
        reloadFileSizes()
    }

    // MARK: - Private Helpers

    private func canDeleteAnything() -> Bool {
        totalDeleteSize() > 0 && (deleteUnplayed || deletePlayed || deleteInProgress)
    }

    private func confirmCleanup() {
        Analytics.track(.downloadsCleanUpButtonTapped)
        let alert = UIAlertController(
            title: L10n.cleanUp,
            message: L10n.downloadedFilesCleanupConfirmation,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: L10n.cancel, style: .cancel))
        alert.addAction(UIAlertAction(title: L10n.delete, style: .destructive) { [weak self] _ in
            self?.performDelete()
        })
        present(alert, animated: true)
    }

    private func performDelete() {
        // the user has chosen what to delete, so we should save that choice for next time
        UserDefaults.standard.set(deleteUnplayed, forKey: Constants.UserDefaults.cleanupUnplayed)
        UserDefaults.standard.set(deleteInProgress, forKey: Constants.UserDefaults.cleanupInProgress)
        UserDefaults.standard.set(deletePlayed, forKey: Constants.UserDefaults.cleanupPlayed)
        UserDefaults.standard.set(includeStarred, forKey: Constants.UserDefaults.cleanupStarred)

        Analytics.track(.downloadsCleanUpCompleted, properties: ["unplayed": deleteUnplayed, "in_progress": deleteInProgress, "played": deletePlayed, "include_starred": includeStarred])

        let formattedUnplayedSize = SizeFormatter.shared.noDecimalFormat(bytes: Int64(unplayedSize))
        let formattedInProgressSize = SizeFormatter.shared.noDecimalFormat(bytes: Int64(inProgressSize))
        let formattedPlayedSize = SizeFormatter.shared.noDecimalFormat(bytes: Int64(playedSize))
        let formattedTmpFilesSize = SizeFormatter.shared.noDecimalFormat(bytes: Int64(tmpFilesSize))
        FileLog.shared.addMessage("[DownloadedFilesViewController] space being used:\n - Unplayed: \(formattedUnplayedSize)\n - InProgress: \(formattedInProgressSize)\n - Played: \(formattedPlayedSize)\n - Temporary: \(formattedTmpFilesSize)")

        let deleteUnplayed = deleteUnplayed
        let deleteInProgress = deleteInProgress
        let deletePlayed = deletePlayed
        let includeStarred = includeStarred
        DispatchQueue.global(qos: .default).async { () in
            EpisodeManager.deleteAllDownloadedFiles(unplayed: deleteUnplayed, inProgress: deleteInProgress, played: deletePlayed, includeStarred: includeStarred)
            if FeatureFlag.cleanUpTmpFiles.enabled {
                // Remove any lingering files in the temporary folder that were not removed above, those should be orphan files
                EpisodeManager.cleanUpTmpFolder()
            }
            MainActor.runOrDispatch {
                self.reloadFileSizes()
            }
        }
    }

    private func reloadFileSizes() {
        let includeStarred = includeStarred
        DispatchQueue.global(qos: .default).async { () in
            let unplayedSize = EpisodeManager.downloadSizeOfUnplayedEpisodes(includeStarred: includeStarred)
            let inProgressSize = EpisodeManager.downloadSizeOfInProgressEpisodes(includeStarred: includeStarred)
            let playedSize = EpisodeManager.downloadSizeOfPlayedEpisodes(includeStarred: includeStarred)
            let tmpFilesSize = FeatureFlag.cleanUpTmpFiles.enabled ? EpisodeManager.tmpFolderSize() : 0

            MainActor.runOrDispatch {
                self.unplayedSize = unplayedSize
                self.inProgressSize = inProgressSize
                self.playedSize = playedSize
                self.tmpFilesSize = tmpFilesSize
                self.settingsTable.reloadData()
            }
        }
    }

    private func totalDeleteSize() -> UInt64 {
        var total = 0 as UInt64
        if deleteUnplayed { total += unplayedSize }
        if deleteInProgress { total += inProgressSize }
        if deletePlayed { total += playedSize }

        return total
    }
}
