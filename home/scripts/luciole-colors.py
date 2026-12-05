import re
import sys
from pathlib import Path


type RGB = tuple[int, int, int]


def mix(base: RGB, tint: RGB, opacity: float) -> RGB:
    red, green, blue = (
        round(under + (over - under) * opacity) for under, over in zip(base, tint)
    )
    return red, green, blue


def hex_color(color: RGB) -> str:
    return "#{:02x}{:02x}{:02x}".format(*color)


def luminance(color: RGB) -> float:
    def linear(channel: int) -> float:
        value = channel / 255
        return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4

    red, green, blue = map(linear, color)
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue


def readable_text(background: RGB, preferred: RGB) -> RGB:
    def contrast(color: RGB) -> float:
        low, high = sorted((luminance(background), luminance(color)))
        return (high + 0.05) / (low + 0.05)

    if contrast(preferred) >= 4.5:
        return preferred
    return max(((0, 0, 0), (255, 255, 255)), key=contrast)


def render_palette(css: str, uniform_surface: str | None = None) -> dict[str, RGB]:
    colors = dict(re.findall(r"^\s*@define-color ([\w-]+) ([^;]+);", css, re.M))
    if uniform_surface is not None:
        colors["window_bg_color"] = uniform_surface

    def read(
        role: str, fallback: RGB | None = None, base: RGB | None = None
    ) -> RGB | None:
        value = colors.get(role, "").strip()
        if re.fullmatch(r"#[\da-fA-F]{6}", value):
            return int(value[1:3], 16), int(value[3:5], 16), int(value[5:7], 16)
        rgba = re.fullmatch(r"rgba\(\s*(\d+),\s*(\d+),\s*(\d+),\s*([\d.]+)\s*\)", value)
        if rgba:
            red, green, blue, alpha = rgba.groups()
            color = int(red), int(green), int(blue)
            return color if base is None else mix(base, color, float(alpha))
        return fallback

    surface = read("window_bg_color")
    text = read("window_fg_color")
    accent = read("accent_color")
    if surface is None or text is None or accent is None:
        return {}

    def color(role: str, fallback: RGB) -> RGB:
        return read(role, fallback, surface) or fallback

    muted = color("secondary_sidebar_fg_color", mix(text, surface, 0.25))
    hover = mix(surface, accent, 0.18)

    palette = {
        "surface": surface,
        "surface_container_low": surface,
        "surface_container": surface,
        "surface_container_high": surface,
        "surface_container_highest": surface,
        "on_surface": readable_text(surface, text),
        "on_surface_variant": readable_text(surface, muted),
        "outline_variant": color("sidebar_border_color", mix(surface, text, 0.12)),
        "hover": hover,
        "on_hover": readable_text(hover, text),
        "shadow": (0, 0, 0),
        "scrim": (0, 0, 0),
    }
    accents = {
        "primary": (accent, "accent_fg_color"),
        "secondary": (color("success_bg_color", muted), "success_fg_color"),
        "tertiary": (color("warning_bg_color", accent), "warning_fg_color"),
        "error": (color("error_bg_color", accent), "error_fg_color"),
    }
    for role, (tint, foreground_role) in accents.items():
        tinted_container = mix(surface, tint, 0.26)
        palette[role] = tint
        palette[f"on_{role}"] = readable_text(tint, color(foreground_role, surface))
        palette[f"{role}_container"] = tinted_container
        palette[f"on_{role}_container"] = readable_text(tinted_container, text)
    return palette


def main() -> None:
    source, destination, *kitty_files = map(Path, sys.argv[1:])
    uniform_surface = None
    if kitty_files:
        backgrounds = re.findall(
            r"^\s*background[ \t]+(#[\da-fA-F]{6})(?=\s|$)",
            kitty_files[0].read_text(),
            re.M,
        )
        if backgrounds:
            uniform_surface = backgrounds[-1]
    palette = render_palette(source.read_text(), uniform_surface)
    if palette:
        destination.parent.mkdir(parents=True, exist_ok=True)
        roles = "".join(
            f'{role} = "{hex_color(value)}"\n' for role, value in palette.items()
        )
        destination.write_text(f"[colors]\n{roles}")


if __name__ == "__main__":
    main()
