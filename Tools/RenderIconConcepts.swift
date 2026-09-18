//
//  RenderIconConcepts.swift
//  Paints candidate Elapse app icons as raster artwork.
//
//  Run with:  make icon-concepts
//  Output:    Tools/out/  (gitignored)
//
//  Round one compared six objects that elapse and the regulator clock won; this
//  round compared six regulators and variant C, the domed Vienna hood, won. The
//  sheet is kept so the alternatives can be re-rendered rather than re-argued.
//
//  The clock itself lives in Regulator.swift. This file is only the catalogue of
//  proportions. Colour is chosen separately — see RenderIconPalettes.swift.
//

import AppKit
import CoreGraphics
import Foundation

// MARK: - Variants

let styles: [RegulatorStyle] = [
    RegulatorStyle(
        slug: "a-baseline", title: "A · Baseline",
        blurb: "the shape that won round one, materials redone",
        caseRect: CGRect(x: 0.288, y: 0.100, width: 0.424, height: 0.810), caseCorner: 0.145,
        faceCenterY: 0.700, faceRadius: 0.178,
        windowRect: CGRect(x: 0.352, y: 0.155, width: 0.296, height: 0.395), windowCorner: 0.100,
        pivotY: 0.660, rodLength: 0.320, swingDegrees: 17, bobRadius: 0.058),

    RegulatorStyle(
        slug: "b-broad", title: "B · Broad",
        blurb: "wider and shorter — aimed squarely at 16 pt",
        caseRect: CGRect(x: 0.215, y: 0.150, width: 0.570, height: 0.700), caseCorner: 0.160,
        faceCenterY: 0.632, faceRadius: 0.192,
        windowRect: CGRect(x: 0.300, y: 0.192, width: 0.400, height: 0.268), windowCorner: 0.125,
        pivotY: 0.625, rodLength: 0.288, swingDegrees: 20, bobRadius: 0.068,
        markerScale: 1.1),

    RegulatorStyle(
        slug: "c-arched", title: "C · Arched",
        blurb: "a domed hood, the way the real thing is built",
        caseRect: CGRect(x: 0.255, y: 0.115, width: 0.490, height: 0.790), caseCorner: 0.090,
        arched: true,
        faceCenterY: 0.660, faceRadius: 0.200,
        windowRect: CGRect(x: 0.330, y: 0.165, width: 0.340, height: 0.300), windowCorner: 0.115,
        pivotY: 0.650, rodLength: 0.310, swingDegrees: 19, bobRadius: 0.066),

    RegulatorStyle(
        slug: "d-open", title: "D · Open Frame",
        blurb: "no back panel — the background is the movement's room",
        caseRect: CGRect(x: 0.240, y: 0.130, width: 0.520, height: 0.745), caseCorner: 0.150,
        openFrame: true,
        faceCenterY: 0.648, faceRadius: 0.188,
        windowRect: CGRect(x: 0.315, y: 0.190, width: 0.370, height: 0.298), windowCorner: 0.125,
        pivotY: 0.640, rodLength: 0.292, swingDegrees: 21, bobRadius: 0.066),

    RegulatorStyle(
        slug: "e-swing", title: "E · Long Swing",
        blurb: "small dial, tall window, the bob doing the talking",
        caseRect: CGRect(x: 0.255, y: 0.110, width: 0.490, height: 0.800), caseCorner: 0.150,
        faceCenterY: 0.742, faceRadius: 0.148,
        windowRect: CGRect(x: 0.310, y: 0.160, width: 0.380, height: 0.415), windowCorner: 0.135,
        pivotY: 0.720, rodLength: 0.375, swingDegrees: 25, bobRadius: 0.085),

    RegulatorStyle(
        slug: "f-graphite", title: "F · Graphite",
        blurb: "B, but the case steps back so the brass reads",
        caseRect: CGRect(x: 0.215, y: 0.150, width: 0.570, height: 0.700), caseCorner: 0.160,
        faceCenterY: 0.632, faceRadius: 0.192,
        windowRect: CGRect(x: 0.300, y: 0.192, width: 0.400, height: 0.268), windowCorner: 0.125,
        pivotY: 0.625, rodLength: 0.288, swingDegrees: 20, bobRadius: 0.068,
        caseMetal: .graphite, markerScale: 1.1),
]

let concepts: [Concept] = styles.map { style in
    Concept(slug: style.slug, title: style.title, blurb: style.blurb) { ctx, s in
        paintRegulator(ctx, s, style)
    }
}

// MARK: - Main

@main
enum RenderIconConcepts {
    static func main() {
        let out = prepareOutputDirectory()
        for concept in concepts {
            writePNG(renderIcon(concept, size: 1024, background: studio),
                     to: out.appendingPathComponent("\(concept.slug).png"))
        }
        renderContactSheet(concepts, title: "Elapse — regulator, variations on proportion",
                           columns: 3, backgrounds: [studio],
                           to: out.appendingPathComponent("contact-sheet.png"))
        renderThumbnailStrip(concepts,
                             title: "Legibility — rendered at 16 / 32 / 64 / 128 pt, shown at equal size",
                             backgrounds: [studio],
                             to: out.appendingPathComponent("small-sizes.png"))
        print("""
        Painted \(concepts.count) regulator variants into Tools/out/
          contact-sheet.png  — the grid
          small-sizes.png    — the real pixel grid at 16/32/64/128 pt
        """)
    }
}
