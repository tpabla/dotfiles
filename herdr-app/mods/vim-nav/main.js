import { View, div } from "gpui-kit";
import { exec, focused, nextCommand, run, terminals } from "herdr";
import { KEYS, navigate } from "./nav.js";

export default class VimNav extends View {
  init(_props, cx) {
    cx.spawn(async (cx) => {
      for (;;) {
        const dir = await nextCommand();
        if (KEYS[dir]) await navigate(dir, { focused, terminals, exec, run });
        cx.notify();
      }
    });
  }

  render() {
    return div();
  }
}
