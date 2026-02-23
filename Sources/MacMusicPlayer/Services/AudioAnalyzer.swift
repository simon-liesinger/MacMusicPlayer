import AVFoundation
import Accelerate

class AudioAnalyzer {
    static func measureLoudness(file url: URL) -> Float? {
        guard let audioFile = try? AVAudioFile(forReading: url) else { return nil }

        let format = audioFile.processingFormat
        let frameCount = AVAudioFrameCount(audioFile.length)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return nil }

        do {
            try audioFile.read(into: buffer)
        } catch {
            return nil
        }

        guard let channelData = buffer.floatChannelData else { return nil }
        let channelCount = Int(format.channelCount)
        let length = Int(buffer.frameLength)

        guard length > 0 else { return nil }

        // Calculate RMS across all channels using Accelerate
        var sumSquares: Float = 0
        for channel in 0..<channelCount {
            var channelMeanSq: Float = 0
            vDSP_measqv(channelData[channel], 1, &channelMeanSq, vDSP_Length(length))
            sumSquares += channelMeanSq
        }

        let rms = sqrt(sumSquares / Float(channelCount))
        guard rms > 0 else { return nil }

        return 20 * log10(rms)
    }
}
