//
//  CountdownCardWidgetView.swift
//  SalatWidget — Widget Extension (Lock Screen)
//
//  Style 3 · "Countdown Card" (accessoryRectangular).
//  Left: a small inset ring (no center text) showing progress to the next
//  prayer. Right: the next prayer's icon + name, exact time, and remaining time.
//

import WidgetKit
import SwiftUI

struct CountdownCardWidgetView: View {
    var entry: SalatEntry

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().strokeBorder(.primary.opacity(0.22), lineWidth: 4)
                Circle().inset(by: 2).trim(from: 0, to: CGFloat(entry.windowProgress))
                    .stroke(.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 34, height: 34)
            .widgetAccentable()
            .accessibilityHidden(true)

            VStack(alignment: .trailing, spacing: 1) {
                if let next = entry.nextObligatory {
                    HStack(spacing: 3) {
                        Image(systemName: next.prayer.symbolName).font(.caption2)
                        Text(LocalizedStringKey(next.prayer.displayName)).font(.headline)
                    }
                    Text(next.date, style: .time)
                        .font(.subheadline).monospacedDigit()
                    (Text("in ") + Text(next.date, style: .relative))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("—").font(.headline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
