# Materials that look real

Recipes for the artwork of an object skin. Each one was drawn by the player and looks right there. Copy them, then change sizes and colors to match the picture. The light comes from the top left in all of them. If your picture is lit from elsewhere, move the highlights and shadows.

## Rules

- **No outlines.** Real things have no black line around them. An edge shows because a light surface meets a dark one. Use `stroke` only for the thin light and dark rim lines below, at 0.5 to 1 unit, and for real lines such as grooves and seams.
- **No flat fills** on anything larger than a few units. Every surface is a gradient, even if its two ends are only a little apart.
- **Shadows are blurred black shapes,** drawn under the part and shifted away from the light. Small parts close to the surface get a small sharp shadow, large or high parts a wide soft one. A part that sits in a hole gets no shadow outside it.
- **Blur works on one shape at a time.** Put `filter="url(#soft)"` on the `rect`, `circle` or `path` itself. On a `<g>` it does nothing. To keep a blurred shape inside an outline, wrap it in a `<g clip-path="…">` and put the filter on the shape inside.
- **Highlights are white at low opacity, shadows black at low opacity,** laid over the base color. That keeps the colors of the picture.
- **Vary the line weights.** Rings, grooves and vents that all have the same width and brightness look drawn. Make some fainter and leave gaps.
- A `clipPath` ignores `clip-rule`. For a ring-shaped clip, draw the inner circle in the opposite direction to the outer one, or use a `mask`.
- Not available: `feDropShadow`, `feTurbulence`, `feOffset`, `feComposite`, `mix-blend-mode`, conic gradients, `<text>` in a chosen typeface.

## Shared definitions

Put these in the `<defs>` of each SVG that uses them.

```svg
<filter id="soft" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="5"/></filter>
<filter id="soft3" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="3"/></filter>
<filter id="soft2" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="1.5"/></filter>
<filter id="soft1" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="0.6"/></filter>
<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".35"/><stop offset=".5" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".5"/></linearGradient>
<linearGradient id="wellRim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#000" stop-opacity=".7"/><stop offset="1" stop-color="#fff" stop-opacity=".22"/></linearGradient>
```

`rim` is the edge of anything raised: light on top, dark below. `wellRim` is the edge of anything sunk in: dark on top, light below. Stroke a shape half a unit inside the real edge with them.

## A body panel in matte plastic or painted metal

Shadow on the desk, gradient body, fine grain, rim.

```svg
<linearGradient id="panel" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3C3D40"/><stop offset="1" stop-color="#262729"/></linearGradient>
<pattern id="grain" width="24" height="24" patternUnits="userSpaceOnUse"><rect x="7.4" y="3.5" width=".45" height=".45" fill="#000" opacity="0.06"/><rect x="12.3" y="8.4" width=".45" height=".45" fill="#fff" opacity="0.13"/><rect x="0.9" y="10.0" width=".45" height=".45" fill="#fff" opacity="0.06"/><rect x="9.8" y="19.0" width=".45" height=".45" fill="#fff" opacity="0.08"/><rect x="14.4" y="21.8" width=".45" height=".45" fill="#000" opacity="0.11"/><rect x="22.5" y="1.1" width=".45" height=".45" fill="#000" opacity="0.09"/><rect x="3.3" y="2.7" width=".45" height=".45" fill="#fff" opacity="0.17"/><rect x="4.2" y="13.4" width=".45" height=".45" fill="#000" opacity="0.11"/><rect x="12.6" y="1.4" width=".45" height=".45" fill="#fff" opacity="0.08"/><rect x="15.6" y="9.8" width=".45" height=".45" fill="#fff" opacity="0.14"/><rect x="10.4" y="6.9" width=".45" height=".45" fill="#000" opacity="0.15"/><rect x="5.6" y="13.2" width=".45" height=".45" fill="#000" opacity="0.18"/><rect x="16.8" y="6.6" width=".45" height=".45" fill="#000" opacity="0.07"/><rect x="9.6" y="17.4" width=".45" height=".45" fill="#fff" opacity="0.12"/><rect x="0.9" y="15.4" width=".45" height=".45" fill="#000" opacity="0.14"/><rect x="20.1" y="7.2" width=".45" height=".45" fill="#000" opacity="0.14"/><rect x="13.3" y="10.5" width=".45" height=".45" fill="#000" opacity="0.19"/><rect x="10.9" y="15.3" width=".45" height=".45" fill="#fff" opacity="0.16"/><rect x="14.9" y="22.8" width=".45" height=".45" fill="#000" opacity="0.09"/><rect x="8.9" y="15.4" width=".45" height=".45" fill="#fff" opacity="0.12"/><rect x="3.9" y="2.7" width=".45" height=".45" fill="#fff" opacity="0.17"/><rect x="3.0" y="5.7" width=".45" height=".45" fill="#fff" opacity="0.18"/><rect x="1.9" y="10.3" width=".45" height=".45" fill="#000" opacity="0.18"/><rect x="18.8" y="19.9" width=".45" height=".45" fill="#fff" opacity="0.11"/><rect x="8.3" y="20.3" width=".45" height=".45" fill="#000" opacity="0.07"/><rect x="4.1" y="5.3" width=".45" height=".45" fill="#fff" opacity="0.12"/><rect x="13.5" y="6.0" width=".45" height=".45" fill="#fff" opacity="0.11"/><rect x="8.5" y="13.0" width=".45" height=".45" fill="#000" opacity="0.15"/><rect x="11.9" y="14.2" width=".45" height=".45" fill="#000" opacity="0.06"/><rect x="20.7" y="17.9" width=".45" height=".45" fill="#000" opacity="0.17"/><rect x="9.0" y="9.2" width=".45" height=".45" fill="#fff" opacity="0.15"/><rect x="1.4" y="1.5" width=".45" height=".45" fill="#fff" opacity="0.07"/><rect x="7.8" y="1.2" width=".45" height=".45" fill="#fff" opacity="0.07"/><rect x="2.3" y="8.4" width=".45" height=".45" fill="#fff" opacity="0.18"/><rect x="14.1" y="3.4" width=".45" height=".45" fill="#fff" opacity="0.10"/><rect x="8.4" y="2.8" width=".45" height=".45" fill="#000" opacity="0.20"/><rect x="10.7" y="11.1" width=".45" height=".45" fill="#fff" opacity="0.07"/><rect x="7.9" y="6.1" width=".45" height=".45" fill="#000" opacity="0.07"/><rect x="0.5" y="21.9" width=".45" height=".45" fill="#000" opacity="0.07"/><rect x="12.5" y="0.6" width=".45" height=".45" fill="#000" opacity="0.20"/><rect x="19.9" y="16.0" width=".45" height=".45" fill="#fff" opacity="0.11"/><rect x="3.8" y="17.8" width=".45" height=".45" fill="#000" opacity="0.17"/><rect x="7.6" y="5.1" width=".45" height=".45" fill="#000" opacity="0.20"/><rect x="19.6" y="18.5" width=".45" height=".45" fill="#000" opacity="0.16"/><rect x="5.2" y="11.9" width=".45" height=".45" fill="#fff" opacity="0.05"/><rect x="0.6" y="6.4" width=".45" height=".45" fill="#fff" opacity="0.15"/></pattern>

<rect x="18" y="22" width="484" height="226" rx="14" fill="#000" opacity=".45" filter="url(#soft)"/>
<rect x="12" y="12" width="496" height="226" rx="14" fill="url(#panel)"/>
<rect x="12" y="12" width="496" height="226" rx="14" fill="url(#grain)"/>
<rect x="12.5" y="12.5" width="495" height="225" rx="13.5" fill="none" stroke="url(#rim)" stroke-width="1"/>
```

The grain is 46 tiny squares scattered in a 24 unit tile, some white and some black, at 5 to 20% opacity. Keep it this faint. For brushed metal use long thin horizontal lines in the tile instead. For wood, a few wavy darker bands along the grain over a brown gradient.

## A well with a button in it

The well is part of the body. The cap and its shadow go in the button's own file, so the pressed drawing can sit lower.

```svg
<linearGradient id="well" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0B0B0C"/><stop offset="1" stop-color="#1D1E20"/></linearGradient>
<radialGradient id="cap" cx=".4" cy=".3" r=".8"><stop offset="0" stop-color="#5A5C61"/><stop offset=".6" stop-color="#2E2F33"/><stop offset="1" stop-color="#18191B"/></radialGradient>

<rect x="34" y="34" width="64" height="44" rx="8" fill="url(#well)"/>
<rect x="34.5" y="34.5" width="63" height="43" rx="7.5" fill="none" stroke="url(#wellRim)" stroke-width="1"/>

<rect x="40" y="43" width="52" height="32" rx="5" fill="#000" opacity=".6" filter="url(#soft2)"/>
<rect x="40" y="39" width="52" height="32" rx="5" fill="url(#cap)"/>
<rect x="40.5" y="39.5" width="51" height="31" rx="4.5" fill="none" stroke="url(#rim)" stroke-width="1"/>
<ellipse cx="60" cy="46" rx="16" ry="4" fill="#fff" opacity=".10" filter="url(#soft2)"/>
```

Pressed: move the cap 1.5 units down, leave out its shadow and the soft highlight, and lay a black shape at 15% over it. Lit: add a glow as in the lamp below, or light up the symbol on the cap.

Symbols on a cap (play, pause, skip arrows) are small filled paths in a light color at 85% opacity, with the same path in black half a unit below it at 50%, which makes them look engraved or printed.

## Chrome and polished tubes

Several light and dark bands across the tube, never one simple gradient. The bands run along the tube, so for a bent tube draw the bend as a thick stroked path three times: the full width in dark gray, 60% of the width in mid gray, and a thin white line at 20% width, shifted toward the light. Blur the last one slightly.

```svg
<linearGradient id="chrome" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#3B3B3B"/><stop offset=".18" stop-color="#C9C9C9"/><stop offset=".38" stop-color="#6E6E6E"/><stop offset=".55" stop-color="#FFFFFF"/><stop offset=".72" stop-color="#8A8A8A"/><stop offset="1" stop-color="#2A2A2A"/></linearGradient>

<rect x="129" y="52" width="12" height="150" rx="6" fill="#000" opacity=".5" filter="url(#soft2)"/>
<rect x="124" y="40" width="12" height="150" rx="6" fill="url(#chrome)"/>
```

## A lamp, lit and unlit

```svg
<radialGradient id="ledOn" cx=".4" cy=".35" r=".7"><stop offset="0" stop-color="#F4FFD8"/><stop offset=".4" stop-color="#A6F23C"/><stop offset="1" stop-color="#3E7A0A"/></radialGradient>
<radialGradient id="ledOff" cx=".4" cy=".35" r=".7"><stop offset="0" stop-color="#5C6B48"/><stop offset="1" stop-color="#1B2412"/></radialGradient>

<circle cx="170" cy="56" r="9" fill="#A6F23C" opacity=".55" filter="url(#soft)"/>
<circle cx="170" cy="56" r="6" fill="#0A0A0A"/>
<circle cx="170" cy="56" r="4.6" fill="url(#ledOn)"/>
<circle cx="168.6" cy="54.4" r="1.2" fill="#fff" opacity=".9"/>

<circle cx="194" cy="56" r="6" fill="#0A0A0A"/>
<circle cx="194" cy="56" r="4.6" fill="url(#ledOff)"/>
<circle cx="192.6" cy="54.4" r="1.2" fill="#fff" opacity=".25"/>
```

The first circle is the glow on the surface around a lit lamp. Leave room for it in the file: a lamp of 12 units needs a drawing of about 30.

## A screen behind glass

```svg
<linearGradient id="glass" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1A1408"/><stop offset="1" stop-color="#0A0803"/></linearGradient>
<linearGradient id="glare" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".16"/><stop offset="1" stop-color="#fff" stop-opacity=".02"/></linearGradient>

<rect x="160" y="80" width="110" height="46" rx="5" fill="url(#well)"/>
<rect x="163" y="83" width="104" height="40" rx="3" fill="url(#glass)"/>
<path d="M163 86 a3 3 0 0 1 3 -3 h98 a3 3 0 0 1 3 3 v6 L163 108z" fill="url(#glare)"/>
<rect x="160.5" y="80.5" width="109" height="45" rx="4.5" fill="none" stroke="url(#wellRim)" stroke-width="1"/>
```

The glare is a slanted band across the top. Text and the analyzer are layout parts drawn over the body, so the glare ends up under them. For glare over the text, put the same path in a `picture.<name>` with `"layer": 2`.

## A machined metal knob or cap

Turned metal shows as light and dark wedges that meet in the middle. Blur each wedge and clip the group to the knob.

```svg
<radialGradient id="metal" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#B9BBBE"/><stop offset=".85" stop-color="#9B9DA1"/><stop offset="1" stop-color="#5F6165"/></radialGradient>
<clipPath id="knob"><circle cx="300" cy="170" r="30"/></clipPath>

<circle cx="303" cy="177" r="33" fill="#000" opacity=".6" filter="url(#soft)"/>
<circle cx="300" cy="170" r="33" fill="#141415"/>
<circle cx="300" cy="170" r="30" fill="url(#metal)"/>
<g clip-path="url(#knob)">
  <path d="M300 170 L270 110 L300 105z M300 170 L330 230 L300 235z" fill="#fff" opacity=".75" filter="url(#soft3)"/>
  <path d="M300 170 L360 150 L362 180z M300 170 L240 190 L238 160z" fill="#000" opacity=".35" filter="url(#soft3)"/>
</g>
<circle cx="300" cy="170" r="29.5" fill="none" stroke="url(#rim)" stroke-width="1"/>
<circle cx="300" cy="170" r="20" fill="none" stroke="#000" stroke-opacity=".12" stroke-width=".5"/>
<circle cx="300" cy="170" r="12" fill="none" stroke="#000" stroke-opacity=".12" stroke-width=".5"/>
<rect x="299" y="142" width="2" height="10" rx="1" fill="#E33"/>
```

For a knob that the player turns (`"style": "knob"`), the wedges are light and must not turn. Put the shadow, the dark ring and the wedges in the body or a still picture, and only the base disc with its mark in `thumb.volume`. Or keep everything in the thumb and accept that the light turns with it on a small knob. A plastic knob with a grip is a dark radial gradient with 24 to 40 short dark lines around its edge.

## A record

Dark radial gradient with a lighter band where the grooves are, a few faint rings, darker gaps between songs, two soft wedges of sheen, then the label.

```svg
<radialGradient id="vinyl" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#0A0A0A"/><stop offset=".36" stop-color="#0A0A0A"/><stop offset=".37" stop-color="#1B1B1C"/><stop offset=".96" stop-color="#121213"/><stop offset=".97" stop-color="#2A2A2B"/><stop offset="1" stop-color="#050505"/></radialGradient>
<clipPath id="disc"><circle cx="420" cy="165" r="78"/></clipPath>

<circle cx="424" cy="172" r="80" fill="#000" opacity=".5" filter="url(#soft)"/>
<circle cx="420" cy="165" r="78" fill="url(#vinyl)"/>
<g fill="none" stroke="#fff" stroke-opacity=".05" stroke-width=".4">
  <circle cx="420" cy="165" r="72"/><circle cx="420" cy="165" r="66"/><circle cx="420" cy="165" r="61"/><circle cx="420" cy="165" r="55"/>
  <circle cx="420" cy="165" r="48"/><circle cx="420" cy="165" r="43"/><circle cx="420" cy="165" r="37"/>
</g>
<g fill="none" stroke="#000" stroke-opacity=".5" stroke-width="1.2"><circle cx="420" cy="165" r="58"/><circle cx="420" cy="165" r="45"/></g>
<g clip-path="url(#disc)">
  <path d="M420 165 L372 60 L420 50z M420 165 L468 270 L420 280z" fill="#fff" opacity=".30" filter="url(#soft)"/>
  <path d="M420 165 L520 120 L530 165z M420 165 L320 210 L310 165z" fill="#fff" opacity=".10" filter="url(#soft)"/>
</g>
<circle cx="420" cy="165" r="27" fill="#8CBF3F"/>
<circle cx="420" cy="165" r="2.2" fill="url(#metal)"/>
```

A record under studio light has much brighter sheen than this: raise the wedges to 45 to 60% and add two or three wide ring-shaped bands in a slightly lighter gray, so it reads as silver bands across black. Match what the picture shows.

When the record spins, the disc, rings and label go in the spinning picture and the sheen wedges in a still picture above it. Give the label something off-center, such as rings of small text marks, a logo shape and a hole pattern, or nobody sees it turn. A CD is the same with rainbow wedges at 25% opacity and a clear hub. A tape reel is a hub with three spokes.

## A screw

```svg
<circle cx="30.6" cy="223" r="5" fill="#000" opacity=".5" filter="url(#soft1)"/>
<circle cx="30" cy="222" r="4.4" fill="url(#metal)"/>
<circle cx="30" cy="222" r="4.4" fill="none" stroke="url(#rim)" stroke-width=".6"/>
<rect x="26.4" y="221.4" width="7.2" height="1.2" rx=".4" fill="#1A1A1A" transform="rotate(35 30 222)"/>
```

Turn each screw's slot to a different angle.

## Other materials

| Material | How |
| --- | --- |
| Rubber, felt, a slip mat | Almost flat dark gradient, no highlight, faint grain, soft wide shadow |
| Glossy plastic | Base gradient, one large soft white ellipse near the light at 15 to 25%, a thin sharp white line along the lit edge |
| Fabric speaker grille | A `pattern` of small dark dots or a fine crosshatch over a mid-tone gradient, with a rim |
| Perforated metal | A `pattern` of dark holes, each with a lighter crescent at its lower edge |
| Wood | Brown gradient, darker wavy bands, a satin highlight strip, darker end grain on the sides |
| Leather, vinyl covering | Mid-tone gradient, coarse grain pattern, stitching as a dashed line with a shadow line beside it |
| Paper label | Flat light color, very faint gradient, no highlight, a thin darker edge |
| Cables | A stroked path in dark gray with a thinner lighter path on top, shifted toward the light, and a blurred shadow path underneath |
