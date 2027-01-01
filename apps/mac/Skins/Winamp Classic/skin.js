const u = 1.5;
const rail = (g, x0, x1, on) => {
  const length = x1 - x0;
  if (length < 14) return;
  const [edge, gold, bright, groove, shade] = on
    ? ["#1E1F25", "#ECCE7A", "#FFFFFF", "#45413C", "#A3946A"]
    : ["#1F1F22", "#86774D", "#909090", "#34302C", "#625A45"];
  g.color(edge).round(x0, 4 * u, length, 7 * u, 2.4);
  g.color(gold).rect(x0 + u, 5 * u, length - 2 * u, u).rect(x0 + u, 9 * u, length - 2 * u, u);
  g.color(bright).rect(x0 + 0.6 * u, 6 * u, length - 1.2 * u, u);
  g.color(groove).rect(x0 + 0.6 * u, 7 * u, length - 1.2 * u, u);
  g.color(shade).rect(x0 + 0.6 * u, 8 * u, length - 1.2 * u, u);
};
draw("titlebar", (g, s) => {
  const w = s.width, h = s.height;
  g.gradient(["#13121D", "#212134", "#2C2C45", "#353554", "#383859", "#2E2E49", "#292940"], 0, 0, w, 0).rect(0, 0, w, h);
  g.color("#222235").rect(0, 12 * u, w, h - 12 * u);
  g.color("#212234").rect(0, 0, w, u);
  g.color("#6E6E81").rect(u, u, w - u, u);
  g.color("#0D0D14").rect(0, 0, u, h);
  g.color("#5B5B62").rect(u, u, u, h - u);
  const text = (s.text || "").toUpperCase(), size = 11.5;
  const length = measure(text, size, "bold");
  const x = Math.round((w - length) / 2);
  rail(g, 24, x - 7, s.on);
  rail(g, x + length + 7, w - 25, s.on);
  g.color(s.on ? "#DEDEE3" : "#9B9BA9").text(text, w / 2, (h - size * 1.15) / 2, size, { align: "center", font: "bold" });
});
draw("scrollKey.thumbAcross", (g, s) => {
  const w = s.width, h = s.height;
  g.color("#4A5A6B").rect(0, 0, w, h);
  g.color(s.pressed ? "#ADBDC6" : "#FFFFFF").rect(0, 0, w - u, h - u);
  g.color(s.pressed ? "#7B8C9C" : "#BDCED6").rect(u, u, w - 2 * u, h - 2 * u);
  if (w < 24) return;
  for (let i = 0; i < 4; i++) {
    const x = Math.round(w / 2 - 5.25 + i * 3);
    g.color(s.pressed ? "#000000" : "#525A31").rect(x, 4.5, 1.5, h - 9);
    g.color(s.pressed ? "#ADBDC6" : "#FFFFFF").rect(x + 1.5, 4.5, 1, h - 9);
  }
});
draw("scrollKey.thumb", (g, s) => {
  const w = s.width, h = s.height;
  if (w > 18.5) return g.image("picture.listThumb" + (s.pressed ? "Held" : ""), 0, 0, w, h);
  g.color("#4A5A6B").rect(0, 0, w, h);
  g.color(s.pressed ? "#ADBDC6" : "#FFFFFF").rect(0, 0, w - u, h - u);
  g.color(s.pressed ? "#7B8C9C" : "#BDCED6").rect(u, u, w - 2 * u, h - 2 * u);
  for (let i = 0; i < 3; i++) {
    const y = Math.round(h / 2 - 3.75 + i * 3);
    g.color(s.pressed ? "#000000" : "#525A31").rect(4.5, y, w - 9, 1.5);
    g.color(s.pressed ? "#ADBDC6" : "#FFFFFF").rect(4.5, y + 1.5, w - 9, 1);
  }
});
draw("scrollTrack", (g, s) => {
  if (!s.across) return;
  g.color("#1C1C2B").rect(0, 0, s.width, s.height);
  g.color("#101019").rect(0, 0, s.width, 1);
  g.color("#5C5C63").rect(0, s.height - 1, s.width, 1);
});
draw("segment", (g, s) => {
  const w = s.width, h = s.height, size = 10.5;
  if (s.on) {
    g.color("#4A5A6B").rect(0, 1, w, h - 2);
    g.color("#FFFFFF").rect(0, 1, w - 1, h - 3);
    g.color("#BDCED6").rect(1, 2, w - 2, h - 4);
  }
  g.color(s.on ? "#393942" : "listText").text(s.text || "", w / 2, (h - size * 1.15) / 2, size, { align: "center", font: "bold" });
});
