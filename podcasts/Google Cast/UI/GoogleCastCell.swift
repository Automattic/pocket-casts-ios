#if !targetEnvironment(macCatalyst)
import UIKit

class GoogleCastCell: ThemeableCell {
    @IBOutlet var deviceIcon: UIImageView!
    @IBOutlet var deviceName: ThemeableLabel!
}

#endif
