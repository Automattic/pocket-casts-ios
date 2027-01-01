import UIKit

class CustomTimeStepper: UIControl {
    private static let buttonWidth: CGFloat = 44
    private static let buttonHeight: CGFloat = 44

    private static let initialHoldTime: TimeInterval = 1
    private static let holdRepetition: TimeInterval = 0.15

    let minusButton = UIButton(type: .custom)
    let plusButton = UIButton(type: .custom)

    override var tintColor: UIColor! {
        didSet {
            minusButton.tintColor = tintColor
            plusButton.tintColor = tintColor
        }
    }

    var minimumValue: TimeInterval = 0 {
        didSet {
            if currentValue < minimumValue {
                currentValue = minimumValue
            }
        }
    }

    var maximumValue: TimeInterval = 2.hours {
        didSet {
            if currentValue > maximumValue {
                currentValue = maximumValue
            }
        }
    }

    var bigIncrements: TimeInterval = 5.minutes
    var smallIncrements: TimeInterval = 1.minute
    var smallIncrementThreshold: TimeInterval = 5.minutes
    var currentValue: TimeInterval = 1.hour {
        didSet {
            accessibilityValue = currentValue.localizedTimeDescription ?? ""
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)

        setup()
    }

    private func setup() {
        isAccessibilityElement = true
        accessibilityTraits = [.adjustable]

        minusButton.setImage(UIImage(named: "player_effects_less"), for: .normal)
        minusButton.addTarget(self, action: #selector(lessTouchUp), for: .touchUpInside)
        minusButton.addTarget(self, action: #selector(touchCancelled), for: .touchCancel)
        minusButton.addTarget(self, action: #selector(touchCancelled), for: .touchUpOutside)
        minusButton.addTarget(self, action: #selector(lessTouchDown), for: .touchDown)
        addSubview(minusButton)

        minusButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            minusButton.leadingAnchor.constraint(equalTo: leadingAnchor),
            minusButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            minusButton.widthAnchor.constraint(equalToConstant: CustomTimeStepper.buttonWidth),
            minusButton.heightAnchor.constraint(equalToConstant: CustomTimeStepper.buttonHeight)
        ])

        plusButton.setImage(UIImage(named: "player_effects_more"), for: .normal)
        plusButton.addTarget(self, action: #selector(moreTouchUp), for: .touchUpInside)
        plusButton.addTarget(self, action: #selector(touchCancelled), for: .touchCancel)
        plusButton.addTarget(self, action: #selector(touchCancelled), for: .touchUpOutside)
        plusButton.addTarget(self, action: #selector(moreTouchDown), for: .touchDown)
        addSubview(plusButton)

        plusButton.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            plusButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            plusButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            plusButton.widthAnchor.constraint(equalToConstant: CustomTimeStepper.buttonWidth),
            plusButton.heightAnchor.constraint(equalToConstant: CustomTimeStepper.buttonHeight)
        ])
    }

    // MARK: - Hold Support

    private var holdTask: Task<Void, Error>?

    private func startHold(_ action: @escaping @MainActor (CustomTimeStepper) -> Void) {
        holdTask?.cancel()

        holdTask = Task { [weak self] in
            try await Task.sleep(for: .seconds(Self.initialHoldTime))
            while let self {
                try await Task.sleep(for: .seconds(Self.holdRepetition))
                try Task.checkCancellation()
                action(self)
            }
        }
    }

    @objc private func lessTouchDown() {
        startHold { $0.performHoldLessDown() }
    }

    private func performHoldLessDown() {
        if currentValue == minimumValue {
            holdTask?.cancel()

            return
        }

        currentValue = max(minimumValue, currentValue - negativeIncrement())
        sendActions(for: .valueChanged)
    }

    @objc private func moreTouchDown() {
        startHold { $0.performHoldMoreDown() }
    }

    private func performHoldMoreDown() {
        if currentValue == maximumValue {
            holdTask?.cancel()

            return
        }

        currentValue = min(maximumValue, currentValue + positiveIncrement())
        sendActions(for: .valueChanged)
    }

    @objc private func touchCancelled() {
        holdTask?.cancel()
    }

    // MARK: - Button Taps

    @objc private func lessTouchUp() {
        performDecrementAction()
    }

    private func performDecrementAction() {
        holdTask?.cancel()
        if currentValue == minimumValue { return }

        currentValue = max(minimumValue, currentValue - negativeIncrement())
        sendActions(for: .valueChanged)
    }

    @objc private func moreTouchUp() {
        performIncrementAction()
    }

    private func performIncrementAction() {
        holdTask?.cancel()
        if currentValue == maximumValue { return }

        currentValue = min(maximumValue, currentValue + positiveIncrement())
        sendActions(for: .valueChanged)
    }

    private func positiveIncrement() -> TimeInterval {
        currentValue < smallIncrementThreshold ? smallIncrements : bigIncrements
    }

    private func negativeIncrement() -> TimeInterval {
        currentValue <= smallIncrementThreshold ? smallIncrements : bigIncrements
    }

    // MARK: - Accessibility actions

    override func accessibilityIncrement() {
        performIncrementAction()
    }

    override func accessibilityDecrement() {
        performDecrementAction()
    }
}
