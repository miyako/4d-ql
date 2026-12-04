import Foundation

enum CanvasInteraction {
    // Runs only in WebKit's isolated client world, not in the preview document's script world.
    static let script = #"""
    (() => {
        const minimum = 0.01;
        const maximum = 8;
        const states = new WeakMap();
        const clamp = value => Math.min(maximum, Math.max(minimum, value));
        function zoom(state, scale, clientX, clientY) {
            if (!Number.isFinite(scale)) return;
            const viewport = state.viewport;
            if (!viewport) return;
            scale = clamp(scale);
            const rect = viewport.getBoundingClientRect();
            const x = clientX - rect.left - viewport.clientLeft;
            const y = clientY - rect.top - viewport.clientTop;
            const contentX = (viewport.scrollLeft + x) / state.scale;
            const contentY = (viewport.scrollTop + y) / state.scale;
            state.scale = scale;
            state.root.style.setProperty(state.scaleProperty, String(scale));
            viewport.scrollLeft = contentX * scale - x;
            viewport.scrollTop = contentY * scale - y;
        }
        for (const root of document.querySelectorAll('.structure-diagram, .form-zoom')) {
            const kind = root.matches('.form-zoom') ? 'form' : 'diagram';
            const viewports = [...root.querySelectorAll(kind === 'form' ? '.form-scroll' : '.diagram-viewport')];
            if (!viewports.length) continue;
            const state = {
                root, scale:1, scaleProperty:`--${kind}-scale`,
                // A form keeps one zoom level across its platform, appearance and page switches.
                get viewport() { return viewports.find(viewport => viewport.getClientRects().length); }
            };
            for (const viewport of viewports) {
                viewport.style.touchAction = 'none';
                viewport.style.overscrollBehavior = 'contain';
                viewport.style.cursor = 'grab';
                let drag;
                viewport.addEventListener('pointerdown', event => {
                    if (event.button !== 0 || !event.target.closest(kind === 'form' ? 'svg' : '.diagram-svg')) return;
                    drag = {id:event.pointerId, x:event.clientX, y:event.clientY,
                            left:viewport.scrollLeft, top:viewport.scrollTop};
                    viewport.setPointerCapture(event.pointerId);
                    viewport.style.cursor = 'grabbing';
                    event.preventDefault();
                });
                viewport.addEventListener('pointermove', event => {
                    if (!drag || drag.id !== event.pointerId) return;
                    viewport.scrollLeft = drag.left - (event.clientX - drag.x);
                    viewport.scrollTop = drag.top - (event.clientY - drag.y);
                });
                const stop = () => { drag = undefined; viewport.style.cursor = 'grab'; };
                viewport.addEventListener('pointerup', stop);
                viewport.addEventListener('pointercancel', stop);
                viewport.addEventListener('lostpointercapture', stop);
                viewport.addEventListener('wheel', event => {
                    if (!event.ctrlKey) return;
                    event.preventDefault();
                    zoom(state, state.scale * Math.exp(-event.deltaY * 0.01), event.clientX, event.clientY);
                }, {passive:false});
                states.set(viewport, state);
            }
        }
        globalThis.fourdCanvasZoom = Object.freeze({
            magnify(x, y, delta) {
                if (![x,y,delta].every(Number.isFinite)) return false;
                const viewport = document.elementFromPoint(x, y)?.closest('.diagram-viewport, .form-scroll');
                const state = states.get(viewport);
                if (!state) return false;
                zoom(state, state.scale * Math.exp(delta), x, y);
                return true;
            }
        });
    })();
    """#
}
