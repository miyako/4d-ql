#if os(macOS)
import XCTest
import WebKit
import FourDFileKit
@testable import FourDQuickLookUI
@testable import FourDRender

private final class PreviewMagnificationEvent: NSEvent {
    private let point: NSPoint
    private let delta: CGFloat
    private let eventPhase: NSEvent.Phase

    init(point: NSPoint, delta: CGFloat, phase: NSEvent.Phase) {
        self.point = point
        self.delta = delta
        self.eventPhase = phase
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override var type: NSEvent.EventType { .magnify }
    override var phase: NSEvent.Phase { eventPhase }
    override var locationInWindow: NSPoint { point }
    override var magnification: CGFloat { delta }
}

@MainActor
final class PreviewWebViewTests: XCTestCase {
    private var mouseEventNumber = 0

    /// Sets an absolute zoom scale through the same Control-wheel path a pinch uses.
    private static let zoomTo = """
    const zoomTo = (root, viewport, property, target) => {
        const current = parseFloat(root.style.getPropertyValue(property)) || 1;
        const rect = viewport.getBoundingClientRect();
        viewport.dispatchEvent(new WheelEvent('wheel', {
            deltaY:-Math.log(target / current) / 0.01, ctrlKey:true,
            clientX:rect.left + viewport.clientLeft + viewport.clientWidth / 2,
            clientY:rect.top + viewport.clientTop + viewport.clientHeight / 2,
            bubbles:true, cancelable:true
        }));
    };
    """

    private func html() -> String {
        let nodes = [
            DiagramNode(id: "A", title: "First", fields: [], position: DiagramPosition(x: 0, y: 0)),
            DiagramNode(id: "B", title: "Last", fields: [], position: DiagramPosition(x: 2000, y: 2000))
        ]
        let diagram = StructureDiagram(nodes: nodes, edges: [])
        var report = Report(title: "Structure")
        report.sections = [
            Section("First", [.structureDiagram(diagram)]),
            Section("Second", [.structureDiagram(diagram)]),
            Section("Metadata", [.text("Unchanged metadata")])
        ]
        return HTMLRenderer().render(report)
    }

    private func load(_ html: String? = nil) -> PreviewWebView {
        let webView = PreviewWebView(frame: NSRect(x: 0, y: 0, width: 860, height: 1000))
        let loaded = expectation(description: "Owned preview loaded")
        webView.loadPreview(html: html ?? self.html()) { error in
            XCTAssertNil(error)
            loaded.fulfill()
        }
        wait(for: [loaded], timeout: 15)
        return webView
    }

    private func evaluate(_ body: String, in webView: WKWebView,
                          world: WKContentWorld? = nil) throws -> Any {
        let evaluated = expectation(description: "Viewer script evaluated")
        var output: Result<Any, Error>?
        webView.callAsyncJavaScript(body, arguments: [:], in: nil, in: world ?? .defaultClient) { result in
            output = result
            evaluated.fulfill()
        }
        wait(for: [evaluated], timeout: 10)
        return try XCTUnwrap(output).get()
    }

    private func formHTML(large: Bool = true) throws -> String {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "form", withExtension: "4DForm",
            subdirectory: "Fixtures/FormProject/Project/Sources/Forms/Controls"))
        var form = try FormFileAnalyzer(platforms: [.macOS, .windows]).analyzeForm(ByteSource(url: fixture))
        if large {
            form.properties["width"] = .integer(2400)
            form.properties["height"] = .integer(1800)
        }
        return HTMLRenderer().render(FormPresenter().formReport(form, initialTheme: .classicLight))
    }

    func testConsecutiveNativeClicksWorkWithoutAKeyWindow() throws {
        let webView = load(try formHTML(large: false))
        let window = NSWindow(contentRect: webView.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = webView
        window.orderFront(nil)
        defer { window.close() }
        for id in ["platform-windows", "platform-macOS", "theme-glassDark", "theme-classicLight",
                   "page-classicLight-2", "page-classicLight-1"] {
            try click("label[for=\"\(id)\"]", in: webView, window: window)
            XCTAssertEqual(try evaluate("return document.getElementById('\(id)').checked;", in: webView) as? Bool, true, id)
        }
    }

    private func click(_ selector: String, in webView: PreviewWebView, window: NSWindow) throws {
        let point = try XCTUnwrap(evaluate("""
        const control = document.querySelector('\(selector)');
        control.scrollIntoView({block:'center'});
        const rect = control.getBoundingClientRect();
        return {x:rect.left + rect.width / 2, y:rect.top + rect.height / 2};
        """, in: webView) as? [String: Double])
        let x = try XCTUnwrap(point["x"])
        let y = try XCTUnwrap(point["y"])
        let location = webView.convert(NSPoint(x: x, y: webView.isFlipped ? y : webView.bounds.height - y), to: nil)
        mouseEventNumber += 1
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: mouseEventNumber, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
            window.sendEvent(event)
            _ = try evaluate("await new Promise(resolve => setTimeout(resolve, 100)); return true;", in: webView)
        }
        XCTAssertFalse(window.isKeyWindow)
    }

    func testLabelSheetArtworkAndZoomShareTheOwnedViewer() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".4lbp")
        try Data("""
        <label version="2" columns="2" rows="2" start="2">
          <size width="200" height="100"/>
          <objects><object type="rect" left="321" top="110.5" right="361" bottom="140.5"
            fill-color="#ff0000" stroke-color="none"/></objects>
        </label>
        """.utf8).write(to: url)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        let webView = load(PreviewPipeline().html(for: url))
        let values = try XCTUnwrap(evaluate("""
        const root = document.querySelector('.label-preview');
        const canvases = [...root.querySelectorAll('.form-scroll>svg')];
        const before = canvases.map(svg => svg.getBoundingClientRect().width);
        const uses = canvases.map(svg => svg.querySelectorAll('use').length);
        const target = document.getElementById(canvases[0].querySelector('use').getAttribute('href').slice(1));
        const fill = getComputedStyle(target.querySelector(':scope > g > rect')).fill;
        \(Self.zoomTo)
        zoomTo(root, root.querySelector('.form-scroll'), '--form-scale', 2);
        return {before, after:canvases.map(svg => svg.getBoundingClientRect().width),
            uses, fill,
            linked:target.id === canvases[1].querySelector('use').getAttribute('href').slice(1)};
        """, in: webView) as? [String: Any])
        XCTAssertEqual(values["before"] as? [Double], [200, 460])
        XCTAssertEqual(values["after"] as? [Double], [400, 920])
        XCTAssertEqual(values["uses"] as? [Int], [1, 3])
        XCTAssertEqual(values["fill"] as? String, "rgb(255, 0, 0)")
        XCTAssertEqual(values["linked"] as? Bool, true)
        let point = try XCTUnwrap(evaluate("""
        const svg = document.querySelector('.label-preview .form-scroll>svg');
        svg.scrollIntoView({block:'start'});
        const rect = svg.getBoundingClientRect();
        return {x:rect.left+40, y:rect.top+40};
        """, in: webView) as? [String: Double])
        let configuration = WKSnapshotConfiguration()
        configuration.rect = NSRect(x: try XCTUnwrap(point["x"]), y: try XCTUnwrap(point["y"]), width: 8, height: 8)
        let captured = expectation(description: "Label artwork painted")
        var image: NSImage?
        webView.takeSnapshot(with: configuration) { result, error in
            XCTAssertNil(error)
            image = result
            captured.fulfill()
        }
        wait(for: [captured], timeout: 10)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image?.tiffRepresentation)))
        let color = try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(color.redComponent, 0.9)
        XCTAssertGreaterThan(color.redComponent - color.greenComponent, 0.7)
        XCTAssertGreaterThan(color.redComponent - color.blueComponent, 0.7)
    }

    func testViewProSheetSelectionFormattingAndZoomWorkInOwnedViewer() throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "enriched", withExtension: "4vp", subdirectory: "Fixtures/ViewPro"))
        let webView = load(PreviewPipeline().html(for: fixture))
        let values = try XCTUnwrap(evaluate("""
        const panels = [...document.querySelectorAll('.vp-panel')];
        const panel = panels.find(p => p.getClientRects().length);
        const table = panel.querySelector('.vp-grid');
        const number = table.querySelector('td[title="B1"]');
        const merged = table.querySelector('td[title="A5"]');
        const rowHeight = table.querySelector('td[title="A11"]').closest('tr').getBoundingClientRect().height;
        const width = table.getBoundingClientRect().width;
        \(Self.zoomTo)
        const zoomRoot = panel.querySelector('.form-zoom');
        zoomTo(zoomRoot, zoomRoot.querySelector('.form-scroll'), '--form-scale', 2);
        const scaledWidth = table.getBoundingClientRect().width;
        const scrollWidth = panel.querySelector('.vp-scroll').scrollWidth;
        const color = getComputedStyle(number).color;
        const background = getComputedStyle(number).backgroundColor;
        const columnWidth = table.querySelector('thead th:nth-child(2)').getBoundingClientRect().width;
        const labels = [...document.querySelectorAll('.vp-tabs label')];
        labels.find(l => l.textContent === 'First').click();
        const first = panels.find(p => p.getClientRects().length);
        return {panelCount:panels.length, number:number.textContent, color, background,
            rowSpan:merged.rowSpan, colSpan:merged.colSpan, columnWidth, rowHeight,
            width, scaledWidth, scrollWidth, first:first.textContent.includes('Bold plain'),
            visible:panels.filter(p => p.getClientRects().length).length};
        """, in: webView) as? [String: Any])
        XCTAssertEqual(values["panelCount"] as? Int, 2)
        XCTAssertEqual(values["visible"] as? Int, 1)
        XCTAssertEqual(values["number"] as? String, "1,234.50")
        XCTAssertEqual(values["color"] as? String, "rgb(18, 52, 86)")
        XCTAssertEqual(values["background"] as? String, "rgb(232, 240, 254)")
        XCTAssertEqual(values["rowSpan"] as? Int, 2)
        XCTAssertEqual(values["colSpan"] as? Int, 3)
        XCTAssertEqual(try XCTUnwrap(values["rowHeight"] as? Double), 20, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(values["columnWidth"] as? Double), 360, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(values["scaledWidth"] as? Double), try XCTUnwrap(values["width"] as? Double) * 2, accuracy: 1)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(values["scrollWidth"] as? Double), try XCTUnwrap(values["scaledWidth"] as? Double) - 1)
        XCTAssertEqual(values["first"] as? Bool, true)
    }

    func testFormZoomBoundsAndScrollExtents() throws {
        let webView = load(try formHTML())
        let values = try XCTUnwrap(evaluate("""
        \(Self.zoomTo)
        const root = document.querySelector('.form-zoom');
        const viewport = [...root.querySelectorAll('.form-scroll')].find(e => e.getClientRects().length);
        const svg = viewport.querySelector('svg');
        const results = [];
        for (const scale of [0.01, 0.1347, 0.8765, 2.345, 8]) {
            zoomTo(root, viewport, '--form-scale', scale);
            results.push({scale, width:svg.getBoundingClientRect().width, height:svg.getBoundingClientRect().height,
                scrollWidth:viewport.scrollWidth, scrollHeight:viewport.scrollHeight,
                viewportWidth:viewport.clientWidth, viewportHeight:viewport.clientHeight});
        }
        zoomTo(root, viewport, '--form-scale', 100);
        const maximum = svg.getBoundingClientRect().width / 2400;
        zoomTo(root, viewport, '--form-scale', 1);
        const reset = svg.getBoundingClientRect().width / 2400;
        zoomTo(root, viewport, '--form-scale', 0.0001);
        return {results, maximum, reset, minimum:svg.getBoundingClientRect().width / 2400,
            controls:document.querySelectorAll('[class*="zoom-controls"], [class*="zoom-choice"], input[type=range]').length};
        """, in: webView) as? [String: Any])
        let results = try XCTUnwrap(values["results"] as? [[String: Any]])
        XCTAssertEqual(results.count, 5)
        for result in results {
            let scale = try XCTUnwrap(result["scale"] as? Double)
            for (dimension, original) in [("Width", 2400.0), ("Height", 1800.0)] {
                let size = try XCTUnwrap(result[dimension.lowercased()] as? Double)
                let extent = try XCTUnwrap(result["scroll\(dimension)"] as? Double)
                let viewport = try XCTUnwrap(result["viewport\(dimension)"] as? Double)
                XCTAssertEqual(size, original * scale, accuracy: 0.1)
                XCTAssertEqual(extent, max(viewport, size), accuracy: 1)
            }
        }
        for (key, expected) in [("maximum", 8.0), ("reset", 1.0), ("minimum", 0.01)] {
            XCTAssertEqual(try XCTUnwrap(values[key] as? Double), expected, accuracy: 0.001)
        }
        XCTAssertEqual(values["controls"] as? Int, 0, "zoom is pinch and Control-scroll only")
    }

    func testNativeFormMagnificationAnchorsCursorWithoutScalingHeadingOrMetadata() throws {
        let webView = load(try formHTML())
        let before = try XCTUnwrap(evaluate("""
        const viewport = [...document.querySelectorAll('.form-scroll')].find(e => e.getClientRects().length);
        viewport.scrollIntoView({block:'start'});
        viewport.scrollLeft = 600;
        viewport.scrollTop = 400;
        const rect = viewport.getBoundingClientRect();
        return {x:rect.left + viewport.clientLeft + 150, y:rect.top + viewport.clientTop + 120,
            heading:document.querySelector('h1').getBoundingClientRect().height,
            themes:document.querySelector('.form-themes').getBoundingClientRect().height,
            caption:document.querySelector('.form-caption').textContent};
        """, in: webView) as? [String: Any])
        let x = try XCTUnwrap(before["x"] as? Double)
        let y = try XCTUnwrap(before["y"] as? Double)
        let magnified = expectation(description: "Native form magnification completed")
        webView.magnifyCanvas(at: NSPoint(x: x, y: webView.isFlipped ? y : webView.bounds.height - y),
                             delta: log(1.37)) { result in
            switch result {
            case .success(let value): XCTAssertEqual(value as? Bool, true)
            case .failure(let error): XCTFail("Magnification failed: \(error)")
            }
            magnified.fulfill()
        }
        wait(for: [magnified], timeout: 10)
        let after = try XCTUnwrap(evaluate("""
        const viewport = [...document.querySelectorAll('.form-scroll')].find(e => e.getClientRects().length);
        const svg = viewport.querySelector('svg');
        return {width:svg.getBoundingClientRect().width, height:svg.getBoundingClientRect().height,
            contentX:(viewport.scrollLeft + 150) / 1.37, contentY:(viewport.scrollTop + 120) / 1.37,
            heading:document.querySelector('h1').getBoundingClientRect().height,
            themes:document.querySelector('.form-themes').getBoundingClientRect().height,
            caption:document.querySelector('.form-caption').textContent,
            scale:document.querySelector('.form-zoom').style.getPropertyValue('--form-scale')};
        """, in: webView) as? [String: Any])
        for (key, expected) in [("width", 2400 * 1.37), ("height", 1800 * 1.37),
                                ("contentX", 750), ("contentY", 520)] {
            XCTAssertEqual(try XCTUnwrap(after[key] as? Double), expected, accuracy: 1)
        }
        for key in ["heading", "themes"] {
            XCTAssertEqual(after[key] as? Double, before[key] as? Double)
        }
        XCTAssertEqual(after["caption"] as? String, before["caption"] as? String)
        XCTAssertEqual(try XCTUnwrap(Double(try XCTUnwrap(after["scale"] as? String))), 1.37, accuracy: 0.0001)
    }

    func testFormZoomPersistsAcrossPlatformAppearanceAndPageSwitches() throws {
        let webView = load(try formHTML(large: false))
        let results = try XCTUnwrap(evaluate("""
        const root = document.querySelector('.form-zoom');
        \(Self.zoomTo)
        zoomTo(root, [...root.querySelectorAll('.form-scroll')].find(e => e.getClientRects().length), '--form-scale', 1.75);
        const results = [];
        for (const platform of root.querySelectorAll('.platform-choice')) {
            root.querySelector(`label[for="${platform.id}"]`).click();
            const panel = root.querySelector(`.form-platform[data-platform="${platform.id.replace('platform-', '')}"]`);
            for (const theme of panel.querySelectorAll('.theme-choice')) {
                panel.querySelector(`label[for="${theme.id}"]`).click();
                const appearance = panel.querySelector(`.form-appearance[data-theme="${theme.id.replace('theme-', '')}"]`);
                for (const page of appearance.querySelectorAll('.page-choice')) {
                    const label = appearance.querySelector(`label[for="${page.id}"]`);
                    if (label) label.click();
                    const svg = [...appearance.querySelectorAll('.form-scroll')]
                        .find(e => e.getClientRects().length).querySelector('svg');
                    results.push({id:page.id, checked:page.checked, width:svg.getBoundingClientRect().width});
                }
            }
        }
        const viewport = [...root.querySelectorAll('.form-scroll')].find(e => e.getClientRects().length);
        zoomTo(root, viewport, '--form-scale', 2.1);
        results.push({id:'after-switch', checked:true, width:viewport.querySelector('svg').getBoundingClientRect().width});
        return results;
        """, in: webView) as? [[String: Any]])
        XCTAssertEqual(results.count, 22)
        for result in results {
            let afterSwitch = result["id"] as? String == "after-switch"
            XCTAssertEqual(result["checked"] as? Bool, true, "\(result)")
            XCTAssertEqual(try XCTUnwrap(result["width"] as? Double), afterSwitch ? 1260 : 1050, accuracy: 0.1)
        }
    }

    func testFormWheelAndDragStayInsideCanvas() throws {
        let webView = load(try formHTML())
        let values = try XCTUnwrap(evaluate("""
        const viewport = [...document.querySelectorAll('.form-scroll')].find(e => e.getClientRects().length);
        const svg = viewport.querySelector('svg');
        viewport.scrollLeft = 600;
        viewport.scrollTop = 400;
        viewport.setPointerCapture = () => {};
        svg.dispatchEvent(new PointerEvent('pointerdown', {
            pointerId:1, button:0, clientX:200, clientY:200, bubbles:true, cancelable:true
        }));
        viewport.dispatchEvent(new PointerEvent('pointermove', {
            pointerId:1, clientX:140, clientY:170, bubbles:true
        }));
        const dragged = [viewport.scrollLeft, viewport.scrollTop];
        viewport.dispatchEvent(new PointerEvent('pointercancel', {pointerId:1, bubbles:true}));
        viewport.dispatchEvent(new PointerEvent('pointermove', {pointerId:1, clientX:0, clientY:0, bubbles:true}));
        const cancelled = [viewport.scrollLeft, viewport.scrollTop];
        const wheel = new WheelEvent('wheel', {deltaY:10, bubbles:true, cancelable:true});
        viewport.dispatchEvent(wheel);
        const normalWidth = svg.getBoundingClientRect().width;
        const rect = viewport.getBoundingClientRect();
        const pinch = new WheelEvent('wheel', {deltaY:-20, ctrlKey:true,
            clientX:rect.left + 100, clientY:rect.top + 100, bubbles:true, cancelable:true});
        viewport.dispatchEvent(pinch);
        const outside = new WheelEvent('wheel', {deltaY:-20, ctrlKey:true, bubbles:true, cancelable:true});
        document.querySelector('.form-themes').dispatchEvent(outside);
        return {dragged, cancelled, cursor:viewport.style.cursor, ordinaryPrevented:wheel.defaultPrevented,
            zoomPrevented:pinch.defaultPrevented, outsidePrevented:outside.defaultPrevented,
            normalWidth, zoomed:svg.getBoundingClientRect().width};
        """, in: webView) as? [String: Any])
        XCTAssertEqual(values["dragged"] as? [Int], [660, 430])
        XCTAssertEqual(values["cancelled"] as? [Int], [660, 430])
        XCTAssertEqual(values["cursor"] as? String, "grab")
        XCTAssertEqual(values["ordinaryPrevented"] as? Bool, false)
        XCTAssertEqual(values["zoomPrevented"] as? Bool, true)
        XCTAssertEqual(values["outsidePrevented"] as? Bool, false)
        XCTAssertEqual(try XCTUnwrap(values["normalWidth"] as? Double), 2400, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(values["zoomed"] as? Double), 2400 * exp(0.2), accuracy: 0.1)
    }

    func testOwnedViewerEnablesPinchZoomWithoutPageScripts() throws {
        let webView = load()
        XCTAssertFalse(webView.configuration.defaultWebpagePreferences.allowsContentJavaScript)
        XCTAssertFalse(webView.configuration.websiteDataStore.isPersistent)
        XCTAssertFalse(webView.allowsMagnification)
        let values = try XCTUnwrap(evaluate("""
        return {
            controls:document.querySelectorAll('[class*="zoom-controls"], [class*="zoom-choice"], input[type=range]').length,
            bridge:typeof globalThis.webkit?.messageHandlers?.fourdCanvasZoom,
            pageScale:window.devicePixelRatio
        };
        """, in: webView) as? [String: Any])
        XCTAssertEqual(values["controls"] as? Int, 0)
        XCTAssertEqual(values["bridge"] as? String, "undefined")
        XCTAssertEqual(try evaluate("return typeof globalThis.fourdCanvasZoom;", in: webView, world: .page) as? String, "undefined")
    }

    func testNativeMagnificationAnchorsCursorAndLeavesOtherContentUnscaled() throws {
        let webView = load()
        let before = try XCTUnwrap(evaluate("""
        const viewport = document.querySelector('.diagram-viewport');
        viewport.scrollLeft = 800;
        viewport.scrollTop = 700;
        const rect = viewport.getBoundingClientRect();
        return {
            x:rect.left + viewport.clientLeft + 150,
            y:rect.top + viewport.clientTop + 120,
            width:viewport.querySelector('svg').getBoundingClientRect().width,
            height:viewport.querySelector('svg').getBoundingClientRect().height,
            heading:document.querySelector('h1').getBoundingClientRect().height,
            metadata:document.querySelectorAll('section')[2].getBoundingClientRect().height,
            other:document.querySelectorAll('.diagram-svg')[1].getBoundingClientRect().width
        };
        """, in: webView) as? [String: Double])
        let x = try XCTUnwrap(before["x"])
        let y = try XCTUnwrap(before["y"])
        let magnified = expectation(description: "Native magnification completed")
        webView.magnifyCanvas(at: NSPoint(x: x, y: webView.isFlipped ? y : webView.bounds.height - y),
                               delta: log(1.37)) { result in
            switch result {
            case .success(let value): XCTAssertEqual(value as? Bool, true)
            case .failure(let error): XCTFail("Magnification failed: \(error)")
            }
            magnified.fulfill()
        }
        wait(for: [magnified], timeout: 10)
        let after = try XCTUnwrap(evaluate("""
        const viewport = document.querySelector('.diagram-viewport');
        return {
            width:viewport.querySelector('svg').getBoundingClientRect().width,
            height:viewport.querySelector('svg').getBoundingClientRect().height,
            contentX:(viewport.scrollLeft + 150) / 1.37,
            contentY:(viewport.scrollTop + 120) / 1.37,
            heading:document.querySelector('h1').getBoundingClientRect().height,
            metadata:document.querySelectorAll('section')[2].getBoundingClientRect().height,
            other:document.querySelectorAll('.diagram-svg')[1].getBoundingClientRect().width
        };
        """, in: webView) as? [String: Double])
        XCTAssertEqual(try XCTUnwrap(after["width"]), try XCTUnwrap(before["width"]) * 1.37, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(after["height"]), try XCTUnwrap(before["height"]) * 1.37, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(after["contentX"]), 950, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(after["contentY"]), 820, accuracy: 1)
        for key in ["heading", "metadata", "other"] { XCTAssertEqual(after[key], before[key]) }
        XCTAssertEqual(try evaluate("""
        return globalThis.fourdCanvasZoom.magnify(10, 10, 0.5);
        """, in: webView) as? Bool, false)
    }

    func testMagnificationEventsSurviveResizingAndReattachmentInsideUnflippedRoot() throws {
        let webView = load()
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 900))
        webView.frame = root.bounds.insetBy(dx: 20, dy: 30)
        webView.autoresizingMask = [.width, .height]
        root.addSubview(webView)
        let window = NSWindow(contentRect: root.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = root
        window.orderFront(nil)
        defer { window.close() }

        for height in [900.0, 760.0, 870.0] {
            window.contentView = NSView(frame: root.frame)
            root.setFrameSize(NSSize(width: 900, height: height))
            window.contentView = root
            let point = try XCTUnwrap(evaluate("""
            const viewport = document.querySelector('.diagram-viewport');
            viewport.scrollIntoView({block:'center'});
            const rect = viewport.getBoundingClientRect();
            return {x:rect.left + 100, y:rect.top + 80};
            """, in: webView) as? [String: Double])
            let x = try XCTUnwrap(point["x"])
            let y = try XCTUnwrap(point["y"])
            let local = NSPoint(x: x, y: webView.isFlipped ? y : webView.bounds.height - y)
            let location = webView.convert(local, to: nil)

            for (delta, expected) in [(log(1.25), 1.25), (-log(1.25), 1.0)] {
                for (phase, amount) in [(NSEvent.Phase.began, 0.0), (.changed, delta)] {
                    webView.magnify(with: PreviewMagnificationEvent(point: location, delta: amount, phase: phase))
                }
                let scale = try XCTUnwrap(evaluate("""
                return Math.round(parseFloat(document.querySelector('.structure-diagram')
                    .style.getPropertyValue('--diagram-scale')) * 100) / 100;
                """, in: webView) as? Double)
                XCTAssertEqual(scale, expected, accuracy: 0.001)
                webView.magnify(with: PreviewMagnificationEvent(point: location, delta: 0, phase: .ended))
            }
        }
    }

    func testWheelZoomBoundsKeepScrollExtentCorrect() throws {
        let webView = load()
        let values = try XCTUnwrap(evaluate("""
        \(Self.zoomTo)
        const root = document.querySelector('.structure-diagram');
        const viewport = root.querySelector('.diagram-viewport');
        const svg = root.querySelector('svg');
        const original = svg.getBoundingClientRect().width;
        const results = [];
        for (const scale of [0.01, 0.1347, 0.8765, 2.345, 8]) {
            zoomTo(root, viewport, '--diagram-scale', scale);
            results.push({scale, width:svg.getBoundingClientRect().width,
                scroll:viewport.scrollWidth, viewport:viewport.clientWidth});
        }
        zoomTo(root, viewport, '--diagram-scale', 100);
        const maximum = svg.getBoundingClientRect().width / original;
        zoomTo(root, viewport, '--diagram-scale', 1);
        const reset = svg.getBoundingClientRect().width / original;
        zoomTo(root, viewport, '--diagram-scale', 0.0001);
        const minimum = svg.getBoundingClientRect().width / original;
        return {original, results, maximum, reset, minimum};
        """, in: webView) as? [String: Any])
        let original = try XCTUnwrap(values["original"] as? Double)
        let results = try XCTUnwrap(values["results"] as? [[String: Any]])
        XCTAssertEqual(results.count, 5)
        for result in results {
            let scale = try XCTUnwrap(result["scale"] as? Double)
            let width = try XCTUnwrap(result["width"] as? Double)
            let viewport = try XCTUnwrap(result["viewport"] as? Double)
            XCTAssertEqual(width, original * scale, accuracy: 0.1)
            XCTAssertEqual(try XCTUnwrap(result["scroll"] as? Double), max(viewport, width), accuracy: 1)
        }
        for (key, expected) in [("maximum", 8.0), ("reset", 1.0), ("minimum", 0.01)] {
            XCTAssertEqual(try XCTUnwrap(values[key] as? Double), expected, accuracy: 0.001)
        }
    }

    func testControlWheelZoomStaysInsideDiagramAndOrdinaryWheelIsNotIntercepted() throws {
        let webView = load()
        let values = try XCTUnwrap(evaluate("""
        const viewport = document.querySelector('.diagram-viewport');
        const rect = viewport.getBoundingClientRect();
        const original = viewport.querySelector('svg').getBoundingClientRect().width;
        const wheel = new WheelEvent('wheel', {deltaY:10, bubbles:true, cancelable:true});
        viewport.dispatchEvent(wheel);
        const normalWidth = viewport.querySelector('svg').getBoundingClientRect().width;
        const pinch = new WheelEvent('wheel', {
            deltaY:-20, ctrlKey:true, clientX:rect.left + 100, clientY:rect.top + 100,
            bubbles:true, cancelable:true
        });
        viewport.dispatchEvent(pinch);
        return {ordinaryPrevented:wheel.defaultPrevented, zoomPrevented:pinch.defaultPrevented,
            original, normalWidth, zoomed:viewport.querySelector('svg').getBoundingClientRect().width};
        """, in: webView) as? [String: Any])
        XCTAssertEqual(values["ordinaryPrevented"] as? Bool, false)
        XCTAssertEqual(values["zoomPrevented"] as? Bool, true)
        let original = try XCTUnwrap(values["original"] as? Double)
        XCTAssertEqual(try XCTUnwrap(values["normalWidth"] as? Double), original)
        XCTAssertEqual(try XCTUnwrap(values["zoomed"] as? Double), original * exp(0.2), accuracy: 0.1)
    }

    func testUntrustedScriptsAndExternalResourcesStayBlocked() throws {
        let webView = load(html().replacingOccurrences(of: "</body>", with: """
        <script>globalThis.untrustedScriptRan = true;</script>
        <iframe srcdoc="<script>parent.untrustedScriptRan=true;</script>"></iframe>
        <img src="https://example.invalid/blocked.png" onerror="globalThis.untrustedScriptRan=true">
        <a href="file:///etc/passwd">File link</a>
        </body>
        """))
        XCTAssertEqual(try evaluate("return typeof globalThis.untrustedScriptRan;", in: webView, world: .page) as? String, "undefined")
        let values = try XCTUnwrap(evaluate("""
        return {
            policies:[...document.querySelectorAll('meta[http-equiv="Content-Security-Policy"]')].map(e => e.content),
            base:document.baseURI,
            scripts:typeof globalThis.fourdCanvasZoom.magnify,
            frames:window.frames.length
        };
        """, in: webView) as? [String: Any])
        let policies = try XCTUnwrap(values["policies"] as? [String])
        XCTAssertTrue(policies.contains { $0.contains("default-src 'none'; script-src 'none'") })
        XCTAssertEqual(values["base"] as? String, "about:blank")
        XCTAssertEqual(values["scripts"] as? String, "function")
    }

    func testPointerDragPansWithoutZoomAndCancellationStopsDragging() throws {
        let webView = load()
        let values = try XCTUnwrap(evaluate("""
        const viewport = document.querySelector('.diagram-viewport');
        const svg = viewport.querySelector('svg');
        const width = svg.getBoundingClientRect().width;
        const captured = [];
        // Synthetic pointer events have no active hardware pointer to capture.
        viewport.setPointerCapture = id => captured.push(id);
        viewport.scrollLeft = 500;
        viewport.scrollTop = 500;
        svg.dispatchEvent(new PointerEvent('pointerdown', {
            pointerId:1, button:0, clientX:200, clientY:200, bubbles:true, cancelable:true
        }));
        viewport.dispatchEvent(new PointerEvent('pointermove', {
            pointerId:1, clientX:140, clientY:170, bubbles:true
        }));
        const dragged = [viewport.scrollLeft, viewport.scrollTop];
        const grabbing = viewport.style.cursor;
        viewport.dispatchEvent(new PointerEvent('pointercancel', {pointerId:1, bubbles:true}));
        viewport.dispatchEvent(new PointerEvent('pointermove', {
            pointerId:1, clientX:0, clientY:0, bubbles:true
        }));
        const cancelled = [viewport.scrollLeft, viewport.scrollTop];
        svg.dispatchEvent(new PointerEvent('pointerdown', {
            pointerId:2, button:2, clientX:200, clientY:200, bubbles:true, cancelable:true
        }));
        viewport.dispatchEvent(new PointerEvent('pointermove', {pointerId:2, clientX:0, clientY:0, bubbles:true}));
        return {captured, dragged, cancelled, grabbing, cursor:viewport.style.cursor,
            rightDrag:[viewport.scrollLeft, viewport.scrollTop], width, afterWidth:svg.getBoundingClientRect().width};
        """, in: webView) as? [String: Any])
        XCTAssertEqual(values["captured"] as? [Int], [1])
        XCTAssertEqual(values["dragged"] as? [Int], [560, 530])
        XCTAssertEqual(values["cancelled"] as? [Int], [560, 530])
        XCTAssertEqual(values["rightDrag"] as? [Int], [560, 530])
        XCTAssertEqual(values["grabbing"] as? String, "grabbing")
        XCTAssertEqual(values["cursor"] as? String, "grab")
        XCTAssertEqual(values["width"] as? Double, values["afterWidth"] as? Double)
    }

    func testExternalAndFileLinkNavigationsAreRejected() throws {
        for destination in ["https://example.invalid/blocked", "file:///etc/passwd"] {
            let webView = load()
            let rejected = expectation(description: "Untrusted navigation rejected")
            let observer = PreviewNavigationObserver(viewer: webView, rejected: rejected)
            webView.navigationDelegate = observer
            webView.load(URLRequest(url: try XCTUnwrap(URL(string: destination))))
            wait(for: [rejected], timeout: 10)
            XCTAssertEqual(webView.url?.absoluteString, "about:blank")
        }
    }

    func testReloadCancelsPreviousCompletionAndReinitializesControls() throws {
        let webView = PreviewWebView(frame: NSRect(x: 0, y: 0, width: 860, height: 1000))
        let cancelled = expectation(description: "Previous load cancelled")
        let loaded = expectation(description: "Replacement load completed")
        webView.loadPreview(html: html()) { error in
            XCTAssertTrue(error is CancellationError)
            cancelled.fulfill()
        }
        webView.loadPreview(html: html()) { error in
            XCTAssertNil(error)
            loaded.fulfill()
        }
        wait(for: [cancelled, loaded], timeout: 15)
        XCTAssertEqual(try evaluate("return typeof globalThis.fourdCanvasZoom?.magnify;", in: webView) as? String, "function")
    }

    func testOtherPreviewFamiliesRemainUsable() throws {
        let fixture = try XCTUnwrap(Bundle.module.url(forResource: "form", withExtension: "4DForm",
            subdirectory: "Fixtures/FormProject/Project/Sources/Forms/Controls"))
        let webView = load(PreviewPipeline().html(for: fixture))
        let values = try XCTUnwrap(evaluate("""
        return {
            forms:document.querySelectorAll('.form-preview').length,
            sliders:document.querySelectorAll('[class*="zoom-controls"]').length,
            formInputs:document.querySelectorAll('.theme-choice').length,
            zoomOutside:globalThis.fourdCanvasZoom.magnify(10, 10, 0.5)
        };
        """, in: webView) as? [String: Any])
        XCTAssertGreaterThan(try XCTUnwrap(values["forms"] as? Int), 0)
        XCTAssertGreaterThan(try XCTUnwrap(values["formInputs"] as? Int), 0)
        XCTAssertEqual(values["sliders"] as? Int, 0)
        XCTAssertEqual(values["zoomOutside"] as? Bool, false)
    }
}

@MainActor
private final class PreviewHTMLLoadObserver: NSObject, WKNavigationDelegate {
    let loaded: XCTestExpectation

    init(loaded: XCTestExpectation) { self.loaded = loaded }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded.fulfill()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        XCTFail("Preview navigation failed: \(error)")
        loaded.fulfill()
    }
}

@MainActor
private final class PreviewNavigationObserver: NSObject, WKNavigationDelegate {
    let viewer: PreviewWebView
    let rejected: XCTestExpectation

    init(viewer: PreviewWebView, rejected: XCTestExpectation) {
        self.viewer = viewer
        self.rejected = rejected
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        viewer.webView(webView, decidePolicyFor: navigationAction) { policy in
            XCTAssertEqual(policy, .cancel)
            decisionHandler(policy)
            self.rejected.fulfill()
        }
    }
}
#endif
