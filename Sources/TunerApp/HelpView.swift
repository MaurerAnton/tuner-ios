// SPDX-License-Identifier: GPL-3.0-only
// Help and About / GPLv3 Licence screens ported from Help.java, help.html, and AboutPreference.java

import SwiftUI
import TunerCore

public struct HelpView: View {
    public let palette: TunerPalette
    @Environment(\.dismiss) private var dismiss

    public init(palette: TunerPalette) {
        self.palette = palette
    }

    public var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(HelpContent.introductionTitle)
                        .font(.title2.bold())
                        .accessibilityIdentifier("helpIntroductionTitle")

                    ForEach(HelpContent.introductionParagraphs, id: \.self) { para in
                        Text(para)
                            .font(.body)
                    }

                    Divider()

                    Text("Using")
                        .font(.title2.bold())

                    ForEach(HelpContent.usingSections) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(section.heading)
                                .font(.headline)
                            ForEach(section.paragraphs, id: \.self) { p in
                                Text(p)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            if let sub = section.subheading {
                                Text(sub)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.top, 2)
                            }
                            ForEach(section.subparagraphs, id: \.self) { sp in
                                Text(sp)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            if let code = section.codeBlock {
                                ScrollView(.horizontal, showsIndicators: true) {
                                    Text(code)
                                        .font(.system(size: 11, design: .monospaced))
                                        .padding(8)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.12)))
                                }
                            }
                        }
                        .padding(.bottom, 6)
                    }

                    Divider()

                    Text("Settings")
                        .font(.title2.bold())

                    ForEach(HelpContent.settingsSections) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(section.heading)
                                .font(.headline)
                            ForEach(section.paragraphs, id: \.self) { p in
                                Text(p)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            if let sub = section.subheading {
                                Text(sub)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.top, 2)
                            }
                            ForEach(section.subparagraphs, id: \.self) { sp in
                                Text(sp)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.bottom, 6)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Help")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("helpDoneButton")
                }
            }
        }
    }
}

public struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: "tuningfork")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundColor(.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(AboutInfo.appName)
                                .font(.title.bold())
                            Text("Version \(AboutInfo.version)")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.bottom, 6)

                    Text(AboutInfo.builtDate)
                        .font(.subheadline)

                    Text(AboutInfo.copyright)
                        .font(.subheadline)

                    Text(AboutInfo.credits)
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    Divider()

                    Text("Upstream Project")
                        .font(.headline)
                    Text("billthefarmer/tuner (commit \(AboutInfo.upstreamCommit))")
                        .font(.subheadline)
                    Link(AboutInfo.upstreamRepoURL, destination: URL(string: AboutInfo.upstreamRepoURL)!)
                        .font(.caption)

                    Text("iOS Port")
                        .font(.headline)
                    Link(AboutInfo.iosRepoURL, destination: URL(string: AboutInfo.iosRepoURL)!)
                        .font(.caption)

                    Divider()

                    Text(AboutInfo.licenceText)
                        .font(.subheadline.weight(.semibold))
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("aboutDoneButton")
                }
            }
        }
    }
}

public struct LicenceView: View {
    @Environment(\.dismiss) private var dismiss

    private let gplText = """
    GNU GENERAL PUBLIC LICENSE
    Version 3, 29 June 2007

    Copyright (C) 2007 Free Software Foundation, Inc. <https://fsf.org/>
    Everyone is permitted to copy and distribute verbatim copies of this license document, but changing it is not allowed.

    Tuner iOS is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.

    This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.

    You should have received a copy of the GNU General Public License along with this program. If not, see <https://www.gnu.org/licenses/>.
    """

    public init() {}

    public var body: some View {
        NavigationView {
            ScrollView {
                Text(gplText)
                    .font(.system(size: 13, design: .monospaced))
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("GNU GPLv3")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("licenceDoneButton")
                }
            }
        }
    }
}
