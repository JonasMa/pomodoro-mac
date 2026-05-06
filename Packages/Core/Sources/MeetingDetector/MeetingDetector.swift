import Foundation
import CoreMediaIO

public final class MeetingDetector {
    private let source: any CameraStateSourcing
    private let scheduler: any PollingScheduling
    private var pollingHandle: (any PollingHandle)?
    private var lastPolledValue: Bool?

    public convenience init() {
        self.init(
            source: CMIOCameraStateSource(),
            scheduler: RunLoopPollingScheduler()
        )
    }

    init(
        source: any CameraStateSourcing,
        scheduler: any PollingScheduling
    ) {
        self.source = source
        self.scheduler = scheduler
    }

    public var isMeetingActive: Bool {
        source.isMeetingActive
    }

    public func startPolling(
        every interval: TimeInterval,
        onChange: @escaping (Bool) -> Void
    ) {
        stopPolling()
        lastPolledValue = isMeetingActive
        pollingHandle = scheduler.schedule(every: interval) { [weak self] in
            guard let self else { return }

            let nextValue = self.isMeetingActive
            guard nextValue != self.lastPolledValue else {
                return
            }

            self.lastPolledValue = nextValue
            onChange(nextValue)
        }
    }

    public func stopPolling() {
        pollingHandle?.cancel()
        pollingHandle = nil
        lastPolledValue = nil
    }
}

protocol CameraStateSourcing {
    var isMeetingActive: Bool { get }
}

protocol PollingScheduling {
    func schedule(
        every interval: TimeInterval,
        _ action: @escaping () -> Void
    ) -> any PollingHandle
}

protocol PollingHandle {
    func cancel()
}

private struct CMIOCameraStateSource: CameraStateSourcing {
    var isMeetingActive: Bool {
        cameraDeviceIDs.contains { deviceID in
            propertyValue(
                for: deviceID,
                selector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)
            ) == 1
        }
    }

    private var cameraDeviceIDs: [CMIODeviceID] {
        let address = propertyAddress(for: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices))
        guard let dataSize = dataSize(
            for: CMIOObjectID(kCMIOObjectSystemObject),
            address: address
        ) else {
            return []
        }

        let elementCount = Int(dataSize) / MemoryLayout<CMIODeviceID>.size
        guard elementCount > 0 else {
            return []
        }

        var deviceIDs = Array(repeating: CMIODeviceID(), count: elementCount)
        var dataUsed = UInt32(0)
        let status = CMIOObjectGetPropertyData(
            CMIOObjectID(kCMIOObjectSystemObject),
            [address],
            0,
            nil,
            dataSize,
            &dataUsed,
            &deviceIDs
        )

        guard status == noErr else {
            return []
        }

        return Array(deviceIDs.prefix(Int(dataUsed) / MemoryLayout<CMIODeviceID>.size))
    }

    private func propertyValue(
        for objectID: CMIOObjectID,
        selector: CMIOObjectPropertySelector
    ) -> UInt32? {
        var value = UInt32(0)
        var dataUsed = UInt32(0)
        let address = propertyAddress(for: selector)
        let status = CMIOObjectGetPropertyData(
            objectID,
            [address],
            0,
            nil,
            UInt32(MemoryLayout<UInt32>.size),
            &dataUsed,
            &value
        )

        guard status == noErr, dataUsed == UInt32(MemoryLayout<UInt32>.size) else {
            return nil
        }

        return value
    }

    private func dataSize(
        for objectID: CMIOObjectID,
        address: CMIOObjectPropertyAddress
    ) -> UInt32? {
        var size = UInt32(0)
        let status = CMIOObjectGetPropertyDataSize(
            objectID,
            [address],
            0,
            nil,
            &size
        )

        guard status == noErr else {
            return nil
        }

        return size
    }

    private func propertyAddress(
        for selector: CMIOObjectPropertySelector
    ) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: selector,
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
    }
}

private final class RunLoopPollingScheduler: PollingScheduling {
    func schedule(
        every interval: TimeInterval,
        _ action: @escaping () -> Void
    ) -> any PollingHandle {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            action()
        }
        RunLoop.main.add(timer, forMode: .common)
        return TimerPollingHandle(timer: timer)
    }
}

private final class TimerPollingHandle: PollingHandle {
    private weak var timer: Timer?

    init(timer: Timer) {
        self.timer = timer
    }

    func cancel() {
        timer?.invalidate()
    }
}
