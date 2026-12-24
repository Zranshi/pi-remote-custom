import path from "node:path"
import react from "@vitejs/plugin-react"
import { defineConfig, type Plugin } from "vite"

/** Inline the single engine chunk so WKWebView can load it from file:// without module CORS issues. */
function inlineEntryForFile(htmlName: string): Plugin {
  return {
    name: "pi-native-engine-inline",
    apply: "build",
    enforce: "post",
    generateBundle: {
      order: "post",
      handler(_options, bundle) {
        const chunks = Object.values(bundle).filter((file) => file.type === "chunk")
        if (chunks.length !== 1) {
          this.error(`pi-native-engine-inline: expected 1 chunk, got ${chunks.length}`)
        }
        const chunk = chunks[0]
        if (chunk.type !== "chunk") return
        const html = bundle[htmlName]
        if (!html || html.type !== "asset") this.error(`${htmlName} not found in bundle`)
        if (html.type !== "asset") return
        let source = typeof html.source === "string" ? html.source : new TextDecoder().decode(html.source)
        const scriptRe = new RegExp(`<script[^>]*src="[^"]*${chunk.fileName.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}"[^>]*></script>`)
        if (!scriptRe.test(source)) this.error(`script tag for ${chunk.fileName} not found in ${htmlName}`)
        source = source.replace(/\s+crossorigin(=("[^"]*"|'[^']*'))?/g, "")
        const code = chunk.code.replace(/<\/script/gi, "<\\/script").replace(/<!--/g, "<\\!--")
        source = source.replace(scriptRe, () => `<script type="module">\n${code}\n</script>`)
        html.source = source
        delete bundle[chunk.fileName]
        if (chunk.sourcemapFileName) delete bundle[chunk.sourcemapFileName]
      },
    },
  }
}

export default defineConfig({
  publicDir: false,
  plugins: [react(), inlineEntryForFile("native.html")],
  resolve: {
    alias: {
      "@": path.resolve(import.meta.dirname, "./src"),
    },
  },
  build: {
    outDir: "../ios-native/PiRemoteNative/Web/native-engine",
    emptyOutDir: true,
    modulePreload: false,
    chunkSizeWarningLimit: 10000,
    rolldownOptions: {
      input: { index: path.resolve(import.meta.dirname, "native.html") },
      output: { codeSplitting: false },
    },
  },
})
