// SPDX-License-Identifier: GPL-3.0-only
// Help and About content ported from upstream res/raw/help.html, strings.xml, and about_dialog.xml

import Foundation

public struct HelpSection: Identifiable {
    public let id = UUID()
    public let heading: String
    public let paragraphs: [String]
    public let subheading: String?
    public let subparagraphs: [String]
    public let codeBlock: String?
}

public enum HelpContent {
    public static let introductionTitle = "Introduction"
    public static let introductionParagraphs = [
        "An iOS accordion and instrument tuner with strobe, staff, spectrum, scope, and multiple notes.",
        "Hold the iPhone or iPad near the instrument, play a note, and observe the display. In portrait the app shows a scope with the input signal, a spectrum showing the processed signal, the main display with the note value, cents error and frequency error, a strobe display or staff display, a meter showing cents error, and a status bar. In landscape the app shows the main display or staff and the meter, with a live signal indicator in the toolbar."
    ]

    public static let usingSections: [HelpSection] = [
        HelpSection(
            heading: "Temperaments",
            paragraphs: [
                "The app defaults to equal temperament and the key of C. 32 historical temperaments are included in Settings. For any temperament other than equal it is necessary to set the key to be used for that temperament. Note that the display may show a cents variation greater than 50 for some notes in some temperaments due to the interval between notes being greater than 100 cents."
            ],
            subheading: "Custom Temperaments",
            subparagraphs: [
                "You may load custom temperaments from the Settings menu. The file should contain one or more entries formatted as Java properties entries. Entries are loaded and displayed in Settings in alphabetical order at the end of the list. Erroneous entries are either ignored or replaced with ones (1.0). Load the file again if it is changed."
            ],
            codeBlock: """
            # Custom Temperaments
            Custom: 1.000000000, 1.067871094, 1.125000000, 1.185185185, \\
                    1.265625000, 1.333333333, 1.423828125, 1.500000000, \\
                    1.601806641, 1.687500000, 1.777777778, 1.898437500

            # 41edo 12 note subset
            41edo: 0.995933333333333, 1.07023430212233, 1.122462048, 1.17711684266417, \\
                   1.26504472893667, 1.3266973308906, 1.42571583230427, 1.49526051927677, \\
                   1.5680347591656, 1.68521247642303, 1.76730548352053, 1.8992638916125
            """
        ),
        HelpSection(
            heading: "Scope",
            paragraphs: [
                "Touch the scope to add an input low-pass Butterworth filter to make it easier to tune bass reeds by reducing harmonics. Touch again to remove it. Touch and hold to add a fundamental filter to remove spurious harmonics. Touch and hold again to remove it."
            ],
            subheading: nil,
            subparagraphs: [],
            codeBlock: nil
        ),
        HelpSection(
            heading: "Spectrum",
            paragraphs: [
                "Touch the spectrum to zoom in to the current note. The display can show up to eight reeds. Touch again to zoom back out. Touch and hold to add a downsampling feature to help with bass reeds. Touch and hold again to remove."
            ],
            subheading: nil,
            subparagraphs: [],
            codeBlock: nil
        ),
        HelpSection(
            heading: "Display",
            paragraphs: [
                "Touch the display to lock the current results. Touch again to remove the lock. Display lock is not preserved if the screen is rotated or the app restarts. Touch and hold the display to switch between displaying the closest result to the reference note and up to eight results."
            ],
            subheading: nil,
            subparagraphs: [],
            codeBlock: nil
        ),
        HelpSection(
            heading: "Strobe and Staff",
            paragraphs: [
                "Touch the strobe to toggle between the strobe display and the musical staff display. Strobe colours are configurable in Settings. Touch and hold to cycle through the themes (Light, Dark, System, White, Black).",
                "The staff shows the current note on a combined treble and bass grand staff. Touch and hold to change the theme. In landscape orientation touch the staff to lock the current results."
            ],
            subheading: nil,
            subparagraphs: [],
            codeBlock: nil
        ),
        HelpSection(
            heading: "Meter",
            paragraphs: [
                "The meter shows the cents error up to plus or minus 50 cents with smooth analog inertia. Touch the meter to copy the results to the clipboard. Touch and hold to prevent the screen from turning off. Touch and hold again to allow the display to turn off. In landscape touch the meter to switch between the text display and the staff."
            ],
            subheading: nil,
            subparagraphs: [],
            codeBlock: nil
        ),
        HelpSection(
            heading: "Status Bar",
            paragraphs: [
                "The status bar shows the input sample rate and the active state of transposition, audio filter, fundamental filter, note filters, downsampling, zoom, lock, multiple notes, keep screen on, and strobe."
            ],
            subheading: nil,
            subparagraphs: [],
            codeBlock: nil
        )
    ]

    public static let settingsSections: [HelpSection] = [
        HelpSection(
            heading: "Input",
            paragraphs: [
                "The input source may be changed. If a source that is not present on the device is selected, an error message will appear. Select the default source or the microphone."
            ],
            subheading: "Audio Filter & Downsample",
            subparagraphs: [
                "Audio filter controls a 120 Hz low-pass Butterworth filter in the audio input before processing.",
                "Downsample controls a downsampling feature on the audio input during processing to help with bass reeds."
            ],
            codeBlock: nil
        ),
        HelpSection(
            heading: "Display & Note Filters",
            paragraphs: [
                "Keep screen on stops the display from turning off. Spectrum zoom controls zooming in to the current note. Solfege switches note names to Do, Re, Mi, Fa, Sol, La, Si. Bach switches B to H and B-flat to B. Multiple notes displays up to eight detected notes simultaneously."
            ],
            subheading: "Fundamental & Note/OOctave Filters",
            subparagraphs: [
                "Fundamental filter suppresses spurious upper harmonics. Note filters let you pick which pitch classes and octaves appear in the display."
            ],
            codeBlock: nil
        ),
        HelpSection(
            heading: "Reference, Transpose, Temperament & Theme",
            paragraphs: [
                "The reference frequency for A4 may be calibrated from 400.00 Hz to 500.00 Hz (e.g. 415 Hz Baroque, 432 Hz, 440 Hz, 466 Hz). Transpose shifts displayed note names by semitones.",
                "The temperament and key items select from 32 historical temperaments plus any custom temperament files. Theme selects Light, Dark, System, White, or Black."
            ],
            subheading: nil,
            subparagraphs: [],
            codeBlock: nil
        )
    ]
}

public enum AboutInfo {
    public static let appName = "Tuner"
    public static let version = "1.0.0"
    public static let upstreamRepoURL = "https://github.com/billthefarmer/tuner"
    public static let upstreamCommit = "bb3848e"
    public static let iosRepoURL = "https://github.com/MaurerAnton/tuner-ios"
    public static let copyright = "Original Android version Copyright \u{00A9} 2014 Bill Farmer. Native iOS port Copyright \u{00A9} 2026 Anton Maurer."
    public static let licenceText = "Licence GNU GPLv3 (GPL-3.0-only)"
    public static let builtDate = "Built 2026"
    public static let credits = "Ported faithfully to native Swift, SwiftUI, AVFoundation, and Accelerate vDSP."
}
