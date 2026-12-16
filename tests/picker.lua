-- Run from the config root with nvim --headless -u NONE -i NONE -l tests/picker.lua
vim.opt.rtp:prepend(vim.fn.getcwd())
local matcher = require("personal.picker.matcher")
local paths = {
  "app/debug_signal_graph.ts",
  "signal.ts",
  "lib/app/sub/UserModel.ts",
  "lib/app/sub/model.spec.ts",
  "lib/myapp/model.ts",
  "lib/app/model.ts",
  "app/SignalGraph.ts",
  "app/signal_graph.ts",
  "app/signal.ts",
  "signal",
}
local files = matcher.index(paths)
local function search(q, roots, history)
  return vim.tbl_map(function(row)
    return row.file.path
  end, matcher.search(files, matcher.parse(q), roots or {}, history or {}))
end
local function equal(actual, expected)
  assert(vim.deep_equal(actual, expected), vim.inspect(actual))
end
local history = { ["app/debug_signal_graph.ts"] = 1 }
equal(search("", {}, history)[1], "app/debug_signal_graph.ts")
equal(search("signal", {}, history), search("signal"))
equal(vim.list_slice(search("signal", { "app/" }), 1, 3), { "signal", "app/signal.ts", "signal.ts" })
equal(search("signal.ts")[1], "signal.ts")
equal(search("Signal"), { "app/SignalGraph.ts" })
equal(vim.list_slice(search("sg"), 1, 2), { "app/SignalGraph.ts", "app/signal_graph.ts" })
equal(search("app/model"), { "lib/app/model.ts", "lib/app/sub/model.spec.ts", "lib/app/sub/UserModel.ts" })
equal(search("app/sub/model"), search("app/sub/ model"))
equal(search("model sub"), search("sub model"))
equal(search("nonexistent"), {})
local ordered = search("s")
files = matcher.index(vim.fn.reverse(paths))
equal(search("s"), ordered)
files = matcher.index({
  "signal_model_signature_test.ts",
  "linked-signal.md",
  "signals.md",
  "signal-forms.md",
  "guide/signals/example.md",
  "signal.md",
})
equal(search("signalmd"), {
  "signal.md",
  "signals.md",
  "signal-forms.md",
  "linked-signal.md",
  "guide/signals/example.md",
  "signal_model_signature_test.ts",
})
equal(search("signal.md")[1], "signal.md")
equal(search("signalMD"), {})
files = matcher.index({ "src/model.ts", "src/model_tests.js", "src/model-extra.ts" })
equal(search("src/modelts"), { "src/model.ts", "src/model-extra.ts", "src/model_tests.js" })
print("Picker tests passed")
