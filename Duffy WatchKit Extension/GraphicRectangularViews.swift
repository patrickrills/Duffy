//
//  GraphicRectangularViews.swift
//  Duffy WatchKit Extension
//
//  Created by Patrick Rills on 1/28/23.
//  Copyright © 2023 Big Blue Fly. All rights reserved.
//

import SwiftUI
import UIKit
import ClockKit

struct GraphicRectangularFullView: View {
    let shoeImage: UIImage
    let title: String
    let titleTintColor: UIColor
    let totalStepsFormatted: String
    
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: -4.0) {
                HStack(alignment: .center) {
                    Image(uiImage: shoeImage.withRenderingMode(.alwaysTemplate))
                        .aspectRatio(contentMode: .fit)
                        .foregroundColor(Color(titleTintColor))
    
                    Text(title)
                        .font(.system(size: 17.0, weight: .medium, design: .rounded))
                        .minimumScaleFactor(0.5)
                        .foregroundColor(Color(titleTintColor))
                }
                
                
                Text(totalStepsFormatted)
                    .font(.system(size: 42.0, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .foregroundColor(Color.white)
                    .complicationForeground()
            }
            
            Spacer()
        }
    }
}

struct GraphicRectangularGaugeView: View {
    let shoeImage: UIImage
    let title: String
    let progress: String
    let tintColor: UIColor
    let goalReached: Bool
    let fillFraction: Double
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0.0) {
            HStack(alignment: .center, spacing: 6.0) {
                Image(uiImage: shoeImage)
                    .renderingMode(.template)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 14.0, height: 14.0)
                    .foregroundColor(Color(tintColor))
                    .complicationForeground()
                
                Text(title)
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .lineLimit(1)
            }
            
            VStack(alignment: .leading, spacing: 4.0) {
                if goalReached {
                    Text(NSLocalizedString("Goal achieved!", comment: ""))
                        .font(.system(.body, design: .rounded, weight: .regular))
                        .lineLimit(1)
                        .foregroundColor(Color(tintColor))
                        .complicationForeground()
                }
                
                Text(progress)
                    .font(.system(.callout, design: .rounded, weight: .regular))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                
                if !goalReached {
                    Gauge(value: fillFraction) {
                        EmptyView()
                    }
                    .gaugeStyle(.accessoryLinearCapacity)
                    .tint(Color(tintColor))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.colorScheme, .dark)
    }
}

struct ComplicationController_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            
            CLKComplicationTemplateGraphicRectangularFullView(GraphicRectangularFullView(shoeImage: UIImage(named: "GraphicRectShoe")!, title: "Steps", titleTintColor: .cyan, totalStepsFormatted: "7,890")).previewContext()
            
            CLKComplicationTemplateGraphicRectangularFullView(GraphicRectangularFullView(shoeImage: UIImage(named: "GraphicRectShoe")!, title: "歩数", titleTintColor: .cyan, totalStepsFormatted: "23,456")).previewContext(faceColor: .green)
            
            CLKComplicationTemplateGraphicRectangularFullView(GraphicRectangularGaugeView(shoeImage: UIImage(named: "GraphicRectShoe")!, title: "3,975 STEPS", progress: "6,025 to go", tintColor: .cyan, goalReached: false, fillFraction: 0.4)).previewContext()
            
            CLKComplicationTemplateGraphicRectangularFullView(GraphicRectangularGaugeView(shoeImage: UIImage(named: "GraphicRectShoe")!, title: "12,345 STEPS", progress: "👟 +2,345", tintColor: .cyan, goalReached: true, fillFraction: 1.0)).previewContext(faceColor: .red)
        }
    }
}
