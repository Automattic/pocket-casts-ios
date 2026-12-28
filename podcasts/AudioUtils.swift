import AVFoundation
import Foundation
import Accelerate
import PocketCastsUtils

class AudioUtils {
    private static let bufferByteSize = Float32(MemoryLayout<Float32>.size)

    class func fadeAudio(_ audio: BufferedAudio, fadeOut: Bool) {
        // Read the channels from the buffer itself: mono files are converted to stereo before playback
        for buffer in UnsafeMutableAudioBufferListPointer(audio.audioBuffer.mutableAudioBufferList) {
            let length = vDSP_Length(buffer.mDataByteSize) / vDSP_Length(bufferByteSize)
            let data = buffer.mData?.bindMemory(to: Float32.self, capacity: Int(length))

            AudioUtils.performFade(fadeOut, length: length, data: data)
        }
    }

    class func performFade(_ fadeOut: Bool, length: vDSP_Length, data: UnsafeMutablePointer<Float32>?) {
        guard let data else { return }

        var ramp = [Float32](repeating: 0, count: Int(length))

        if fadeOut {
            vDSP_vgen([1.0], [0.0], &ramp, 1, length)
        } else {
            vDSP_vgen([0.0], [1.0], &ramp, 1, length)
        }

        vDSP_vmul(data, 1, ramp, 1, data, 1, length)
    }


    class func calculateStereoRms(_ leftBuffer: AudioBuffer, rightBuffer: AudioBuffer) -> Float32 {
        let leftRms = calculateRms(leftBuffer)
        let rightRms = calculateRms(rightBuffer)

        return (leftRms + rightRms) / 2
    }

    class func calculateRms(_ audioBuffer: AudioBuffer) -> Float32 {
        let bufferSize = Float32(audioBuffer.mDataByteSize) / bufferByteSize
        guard let buffer = audioBuffer.mData?.bindMemory(to: Float32.self, capacity: Int(bufferSize)) else { return 0 }

        let stride = vDSP_Stride(1)

        let n = vDSP_Length(bufferSize)

        var c = Float32()

        vDSP_rmsqv(buffer,
                   stride,
                   &c,
                   n)

        return c
    }
}
