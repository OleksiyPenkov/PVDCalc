# PVDCalc Universal Mask Design Module — Implementation Plan

See `docs/superpowers/specs/2026-12-23-mask-design-module-design.md` for the full specification.

## Tasks
1. Docs + `src/core/PVDCalc.Mask.pas` + initial `tests/Test.MaskDesign.pas`
2. `src/core/PVDCalc.MaskCAD.pas` (DXF R12, SVG 1:1 mm, CSV export & import)
3. CPU ray-tracing & exact crossing recording (`PVDCalc.Geometry.pas`, `PVDCalc.TransportMC.pas`)
4. D3D11 GPU ray-tracing & partitioned crossing recording (`PVDCalc.GpuTransport.pas`)
5. Backward-compatible `.pvdx` schema & deep cloning (`PVDCalc.ProjectIO.pas` + callers)
6. Inverse mask optimization engine & full-MC verification (`src/core/PVDCalc.MaskOpt.pas`)
7. CLI `mask-design` subcommand & masked `calc` (`PVDCalc.CliRunner.pas`)
8. MCP `design_mask` (async) & `export_mask` (sync) tools + smoke updates (`PVDCalc.McpTools.pas`)
9. GUI `frame_MaskDesign.pas/.dfm`, `PlotRenderer.pas`, `GuiWorker.pas`, `frm_Main.pas/.dfm`
10. End-to-end build, full DUnitX suite, headless GUI smoke, MCP stdio smoke
