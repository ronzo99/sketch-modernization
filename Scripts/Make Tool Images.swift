// Make Tool Images.swift
//
// Draws the tool palette images (Arrow, Box, Oval, Line, TextArea) and the crosshairs
// cursor (Cross) as vector shapes, and writes each one into Resources/Assets.xcassets as an image
// set with a 1x and a 2x PNG. The shapes, colors and layout follow Apple's original 32 by 32 pixel art, so the tools
// keep their classic look but stay sharp on Retina displays.
//
// Run it from the project folder:
//
//	swift "Scripts/Make Tool Images.swift"
//
// It's not part of any target.

import AppKit

// The original art is drawn on a grid of points with the origin at the top left, so every image is
// drawn in a flipped coordinate system.
typealias Drawing = (CGContext) -> Void

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CGColor {
	CGColor(srgbRed: red, green: green, blue: blue, alpha: 1.0)
}

let black = color(0.0, 0.0, 0.0)
let white = color(1.0, 1.0, 1.0)
let outline = color(0.1, 0.1, 0.1)

// Make a bitmap of the drawing at one scale, with its size in points.
func bitmap(size: CGSize, scale: CGFloat, drawing: Drawing) -> NSBitmapImageRep {
	let pixelsWide = Int(size.width * scale)
	let pixelsHigh = Int(size.height * scale)
	let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
	let context = CGContext(data: nil, width: pixelsWide, height: pixelsHigh, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
	context.translateBy(x: 0.0, y: CGFloat(pixelsHigh))
	context.scaleBy(x: scale, y: -scale)
	context.setLineJoin(.round)
	drawing(context)
	let rep = NSBitmapImageRep(cgImage: context.makeImage()!)
	rep.size = size
	return rep
}

let assetCatalogURL = URL(fileURLWithPath: "Resources/Assets.xcassets")

// Write the drawing as an image set in the asset catalog, with a 1x and a 2x PNG.
func writeImage(named name: String, size: CGSize, drawing: @escaping Drawing) throws {
	let imageSetURL = assetCatalogURL.appendingPathComponent(name).appendingPathExtension("imageset")
	try FileManager.default.createDirectory(at: imageSetURL, withIntermediateDirectories: true)
	var images: [String] = []
	for scale in [1, 2] {
		let rep = bitmap(size: size, scale: CGFloat(scale), drawing: drawing)
		guard let data = rep.representation(using: .png, properties: [:]) else {
			throw CocoaError(.fileWriteUnknown)
		}
		let fileName = scale == 1 ? "\(name).png" : "\(name)@\(scale)x.png"
		try data.write(to: imageSetURL.appendingPathComponent(fileName))
		images.append("""
		    {
		      "filename" : "\(fileName)",
		      "idiom" : "mac",
		      "scale" : "\(scale)x"
		    }
		""")
	}
	let contents = """
	{
	  "images" : [
	\(images.joined(separator: ",\n"))
	  ],
	  "info" : {
	    "author" : "xcode",
	    "version" : 1
	  }
	}

	"""
	try contents.write(to: imageSetURL.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
	print("Wrote \(imageSetURL.path)")
}

// Fill and outline a shape the way the original art does, with a one-point dark edge.
func fillAndOutline(_ context: CGContext, _ path: CGPath, fill: CGColor) {
	context.addPath(path)
	context.setFillColor(fill)
	context.fillPath()
	context.addPath(path)
	context.setStrokeColor(outline)
	context.setLineWidth(1.0)
	context.strokePath()
}

// Stroke a straight line with round caps.
func line(_ context: CGContext, from start: CGPoint, to end: CGPoint, width: CGFloat, color lineColor: CGColor) {
	context.move(to: start)
	context.addLine(to: end)
	context.setLineCap(.round)
	context.setLineWidth(width)
	context.setStrokeColor(lineColor)
	context.strokePath()
}

let toolSize = CGSize(width: 32.0, height: 32.0)

// The selection tool: the classic arrow pointer. A thin white edge keeps it visible on dark buttons.
try writeImage(named: "Arrow", size: toolSize) { context in
	let arrow = CGMutablePath()
	arrow.addLines(between: [
		CGPoint(x: 10.5, y: 8.5),
		CGPoint(x: 10.5, y: 20.0),
		CGPoint(x: 13.2, y: 17.6),
		CGPoint(x: 15.3, y: 22.6),
		CGPoint(x: 17.2, y: 21.8),
		CGPoint(x: 15.1, y: 16.9),
		CGPoint(x: 18.6, y: 16.9),
	])
	arrow.closeSubpath()
	context.addPath(arrow)
	context.setStrokeColor(white)
	context.setLineWidth(2.0)
	context.strokePath()
	context.addPath(arrow)
	context.setFillColor(black)
	context.fillPath()
}

// The box tool: a black square behind a brown box and a cyan box. The edges sit on whole points.
try writeImage(named: "Box", size: toolSize) { context in
	context.setFillColor(black)
	context.fill(CGRect(x: 4.0, y: 4.0, width: 13.0, height: 12.0))
	fillAndOutline(context, CGPath(rect: CGRect(x: 13.5, y: 6.5, width: 14.0, height: 14.0), transform: nil), fill: color(0.67, 0.43, 0.32))
	fillAndOutline(context, CGPath(rect: CGRect(x: 7.5, y: 10.5, width: 10.0, height: 17.0), transform: nil), fill: color(0.52, 1.0, 0.93))
}

// The oval tool: overlapping orange, blue, white and yellow circles.
try writeImage(named: "Oval", size: toolSize) { context in
	func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ fill: CGColor) {
		fillAndOutline(context, CGPath(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2.0, height: radius * 2.0), transform: nil), fill: fill)
	}
	circle(21.0, 21.5, 6.8, color(1.0, 0.55, 0.3))
	circle(10.5, 19.5, 7.0, color(0.2, 0.2, 0.53))
	circle(11.5, 8.5, 6.0, white)
	circle(24.5, 12.5, 4.6, color(0.8, 0.8, 0.33))
}

// The line tool: crossing lines in six colors.
try writeImage(named: "Line", size: toolSize) { context in
	let width: CGFloat = 1.6
	line(context, from: CGPoint(x: 4.8, y: 8.8), to: CGPoint(x: 14.8, y: 27.2), width: width, color: color(0.1, 0.15, 0.3))
	line(context, from: CGPoint(x: 26.5, y: 5.6), to: CGPoint(x: 3.6, y: 12.6), width: width, color: color(0.38, 0.38, 0.38))
	line(context, from: CGPoint(x: 22.8, y: 2.6), to: CGPoint(x: 5.0, y: 20.4), width: width, color: color(1.0, 0.35, 0.0))
	line(context, from: CGPoint(x: 10.6, y: 4.2), to: CGPoint(x: 22.0, y: 15.4), width: width, color: color(0.2, 0.35, 1.0))
	line(context, from: CGPoint(x: 27.6, y: 16.3), to: CGPoint(x: 6.4, y: 24.4), width: width, color: color(0.07, 0.62, 0.13))
	line(context, from: CGPoint(x: 15.4, y: 16.4), to: CGPoint(x: 28.6, y: 23.2), width: width, color: color(0.93, 0.2, 0.23))
}

// The text tool: a calligraphic capital A with a swash crossbar. A thin white edge keeps it visible on dark buttons.
try writeImage(named: "TextArea", size: toolSize) { context in
	func strokes(_ lineColor: CGColor, extra: CGFloat) {
		line(context, from: CGPoint(x: 23.4, y: 8.2), to: CGPoint(x: 7.0, y: 23.9), width: 1.8 + extra, color: lineColor)
		line(context, from: CGPoint(x: 23.7, y: 8.4), to: CGPoint(x: 20.0, y: 22.4), width: 3.0 + extra, color: lineColor)
		line(context, from: CGPoint(x: 9.8, y: 17.0), to: CGPoint(x: 23.0, y: 17.0), width: 2.4 + extra, color: lineColor)
		line(context, from: CGPoint(x: 11.4, y: 15.2), to: CGPoint(x: 10.4, y: 16.6), width: 1.2 + extra, color: lineColor)
		context.move(to: CGPoint(x: 19.8, y: 22.6))
		context.addQuadCurve(to: CGPoint(x: 23.0, y: 20.2), control: CGPoint(x: 21.8, y: 23.2))
		context.setLineWidth(1.3 + extra)
		context.setStrokeColor(lineColor)
		context.strokePath()
	}
	strokes(white, extra: 1.5)
	strokes(black, extra: 0.0)
}

// The crosshairs cursor for creating graphics. It's 15 points square so that its center, where
// SKTGraphic puts the hot spot, falls in the middle of the one-point lines at both scales. A white
// edge keeps it visible over dark graphics.
try writeImage(named: "Cross", size: CGSize(width: 15.0, height: 15.0)) { context in
	let center: CGFloat = 7.5
	context.setFillColor(white)
	context.fill(CGRect(x: center - 1.5, y: 0.0, width: 3.0, height: 15.0))
	context.fill(CGRect(x: 0.0, y: center - 1.5, width: 15.0, height: 3.0))
	context.setFillColor(black)
	context.fill(CGRect(x: center - 0.5, y: 0.5, width: 1.0, height: 14.0))
	context.fill(CGRect(x: 0.5, y: center - 0.5, width: 14.0, height: 1.0))
}
