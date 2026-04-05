#!/usr/bin/env swift
// 앱 아이콘 생성 스크립트
// 실행: swift scripts/generate_icon.swift

import AppKit
import CoreGraphics

let sizes: [(Int, Int)] = [
    (16, 1), (16, 2),
    (32, 1), (32, 2),
    (128, 1), (128, 2),
    (256, 1), (256, 2),
    (512, 1), (512, 2)
]

let outputDir = "Sources/GameOnMac/Resources/Assets.xcassets/AppIcon.appiconset"

func drawIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()

    let ctx = NSGraphicsContext.current!.cgContext

    // 배경 그라디언트 (다크 퍼플 → 블루)
    let colors = [
        CGColor(red: 0.12, green: 0.08, blue: 0.28, alpha: 1),
        CGColor(red: 0.08, green: 0.18, blue: 0.52, alpha: 1)
    ]
    let locations: [CGFloat] = [0.0, 1.0]
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: colors as CFArray,
                               locations: locations)!

    let radius = size * 0.22
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(gradient,
                           start: CGPoint(x: 0, y: size),
                           end: CGPoint(x: size, y: 0),
                           options: [])

    // 게임패드 심볼 그리기
    let symbolSize = size * 0.54
    let symbolX = (size - symbolSize) / 2
    let symbolY = (size - symbolSize) / 2 + size * 0.03

    if let symbol = NSImage(systemSymbolName: "gamecontroller.fill",
                            accessibilityDescription: nil) {
        let config = NSImage.SymbolConfiguration(pointSize: symbolSize * 0.72, weight: .medium)
        let colored = symbol.withSymbolConfiguration(config)!

        NSColor.white.withAlphaComponent(0.92).set()
        colored.draw(in: CGRect(x: symbolX, y: symbolY, width: symbolSize, height: symbolSize))
    }

    // "MAC" 텍스트
    let fontSize = size * 0.10
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
        .foregroundColor: NSColor.white.withAlphaComponent(0.55)
    ]
    let text = "WINDOWS ON MAC" as NSString
    let textSize = text.size(withAttributes: attrs)
    text.draw(at: CGPoint(
        x: (size - textSize.width) / 2,
        y: size * 0.08
    ), withAttributes: attrs)

    image.unlockFocus()
    return image
}

func savePNG(_ image: NSImage, to path: String) {
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:])
    else { return }
    try? png.write(to: URL(fileURLWithPath: path))
}

// 생성
for (baseSize, scale) in sizes {
    let pixelSize = CGFloat(baseSize * scale)
    let icon = drawIcon(size: pixelSize)
    let filename = scale == 1
        ? "AppIcon_\(baseSize)x\(baseSize).png"
        : "AppIcon_\(baseSize)x\(baseSize)@2x.png"
    savePNG(icon, to: "\(outputDir)/\(filename)")
    print("✅ \(filename) (\(Int(pixelSize))x\(Int(pixelSize))px)")
}

print("Done!")
