// Builds the page into ../docs, which GitHub Pages serves from the main branch.
import { build } from "esbuild";
import { copyFile, readFile, writeFile } from "node:fs/promises";
const out = "../docs/";
await build({ entryPoints: ["src/main.js"], bundle: true, minify: true, format: "esm", target: "es2022", outfile: out + "main.js", legalComments: "eof", loader: { ".json": "json" } });
await copyFile("node_modules/@fontsource-variable/archivo/files/archivo-latin-wdth-normal.woff2", out + "archivo.woff2");
await copyFile("node_modules/@fontsource/commit-mono/files/commit-mono-latin-400-normal.woff2", out + "commit-mono.woff2");
for (const f of ["index.html", "style.css", "favicon.svg"]) await copyFile("src/" + f, out + f);
await copyFile("node_modules/@fontsource-variable/archivo/LICENSE", out + "archivo-LICENSE.txt");
await copyFile("node_modules/@fontsource/commit-mono/LICENSE", out + "commit-mono-LICENSE.txt");
await writeFile(out + ".nojekyll", "");
console.log((await readFile(out + "main.js")).length + " bytes of script");
