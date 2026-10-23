// Licensed under GPL-3.0. See LICENSE.
//
//  SplitCardView.swift
//  Nook
//
//  Created by Maciek Bagiński on 09/12/2025.
//

import SwiftUI
import NookDesign

struct SplitCardView: View {
    var icon: String
    var text: String
    var isTabHovered: Bool
    var accentColor: Color = .blue
    /// The card's outer size, padding included.
    var size = CGSize(width: 253, height: 410)
    
    private var currentTextColor: Color {
        isTabHovered ? accentColor : .white
    }
    
    var body: some View {
        ZStack {
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(NookDesign.Font.heading)
                    .foregroundStyle(currentTextColor)
                Text(text)
                    .font(NookDesign.Font.secondary)
                    .lineLimit(1)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(currentTextColor)
                    .frame(maxWidth: .infinity)
            }
            .opacity(0.6)
            
            NookDesign.Radius.shape(NookDesign.Radius.lg)
                .strokeBorder(currentTextColor, style: StrokeStyle(lineWidth: 2, dash: [7,10]))
                .opacity(0.3)
        }
        .frame(width: max(1, size.width - 16), height: max(1, size.height - 16))
        .padding(8)
        .background(
            Color(currentTextColor)
                .opacity(0.1)
        )
        .nookFloatingSurface(in: NookDesign.Radius.shape(NookDesign.Radius.lg))
        .animation(NookDesign.Motion.standard, value: currentTextColor)
    }
}
