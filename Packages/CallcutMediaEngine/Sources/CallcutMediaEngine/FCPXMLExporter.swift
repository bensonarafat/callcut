import Foundation
import CallcutCore

/// Exports a `CallcutProject` and `CompiledTimeline` as valid Final Cut Pro XML v1.11 (`.fcpxml`),
/// allowing pro editors to refine Callcut rough cuts inside Final Cut Pro or DaVinci Resolve.
public enum FCPXMLExporter {
    public static func generateXML(for project: CallcutProject, mediaURL: URL) -> String {
        let timeline = TimelineCompiler.compile(project)
        let fps = max(24, Int(project.media.fps.rounded()))
        let dims = project.aspectRatio.renderSize(is4K: false)
        let escapedName = xmlEscape(project.name)
        let escapedSrc = xmlEscape(mediaURL.absoluteString)

        func rational(_ ms: Int) -> String {
            "\(ms)/1000s"
        }

        var spineClips: [String] = []
        for segment in timeline.segments {
            let offset = rational(segment.outputRangeMs.startMs)
            let start = rational(segment.sourceRangeMs.startMs)
            let duration = rational(segment.sourceRangeMs.durationMs)
            var markers: [String] = []

            for zoom in timeline.zooms where segment.outputRangeMs.overlaps(zoom.outputRangeMs) {
                let markerOffsetMs = max(segment.outputRangeMs.startMs, zoom.outputRangeMs.startMs)
                let relSourceMs = segment.sourceRangeMs.startMs + (markerOffsetMs - segment.outputRangeMs.startMs)
                markers.append(
                    "                    <marker start=\"\(rational(relSourceMs))\" duration=\"100/1000s\" value=\"Callcut Zoom \(Int((zoom.scale * 100).rounded()))%\"/>"
                )
            }

            for callout in timeline.callouts where segment.outputRangeMs.overlaps(callout.outputRangeMs) {
                let markerOffsetMs = max(segment.outputRangeMs.startMs, callout.outputRangeMs.startMs)
                let relSourceMs = segment.sourceRangeMs.startMs + (markerOffsetMs - segment.outputRangeMs.startMs)
                markers.append(
                    "                    <marker start=\"\(rational(relSourceMs))\" duration=\"100/1000s\" value=\"Callout: \(xmlEscape(callout.text))\"/>"
                )
            }

            if markers.isEmpty {
                spineClips.append(
                    "                <asset-clip ref=\"r2\" offset=\"\(offset)\" name=\"\(escapedName)_\(segment.id + 1)\" start=\"\(start)\" duration=\"\(duration)\" format=\"r1\"/>"
                )
            } else {
                let markerBlock = markers.joined(separator: "\n")
                spineClips.append("""
                                <asset-clip ref="r2" offset="\(offset)" name="\(escapedName)_\(segment.id + 1)" start="\(start)" duration="\(duration)" format="r1">
                \(markerBlock)
                                </asset-clip>
                """)
            }
        }

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE fcpxml>
        <fcpxml version="1.11">
            <resources>
                <format id="r1" name="FFVideoFormat\(dims.height)p\(fps)" frameDuration="1/\(fps)s" width="\(dims.width)" height="\(dims.height)"/>
                <asset id="r2" name="\(xmlEscape(project.media.fileName))" start="0s" duration="\(rational(project.media.durationMs))" hasVideo="1" hasAudio="1" format="r1">
                    <media-rep kind="original-media" src="\(escapedSrc)"/>
                </asset>
            </resources>
            <library>
                <event name="Callcut Exports">
                    <project name="\(escapedName)">
                        <sequence format="r1" duration="\(rational(timeline.totalOutputDurationMs))" tcStart="0s" tcFormat="NDF">
                            <spine>
        \(spineClips.joined(separator: "\n"))
                            </spine>
                        </sequence>
                    </project>
                </event>
            </library>
        </fcpxml>
        """
    }

    public static func write(for project: CallcutProject, mediaURL: URL, to outputURL: URL) throws {
        let xml = generateXML(for: project, mediaURL: mediaURL)
        try xml.write(to: outputURL, atomically: true, encoding: .utf8)
    }

    private static func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
