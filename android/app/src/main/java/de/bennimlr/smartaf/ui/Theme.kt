package de.bennimlr.smartaf.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

/** Design tokens from docs/ui-spec.md (editorial minimalism), the same as the Mac app */
data class Palette(
    val bg: Color, val side: Color, val line: Color, val fg: Color, val mute: Color, val faint: Color,
    val accent: Color, val accentSoft: Color, val amber: Color, val amberSoft: Color, val good: Color, val raise: Color,
    val dark: Boolean,
)

val LightPalette = Palette(
    bg = Color(0xFFFAF9F6), side = Color(0xFFF3F1EC), line = Color(0xFFE4E1DA), fg = Color(0xFF1D1C1A), mute = Color(0xFF76716A),
    faint = Color(0xFFB3AEA5), accent = Color(0xFF2E56C9), accentSoft = Color(0x172E56C9), amber = Color(0xFFC98A0E),
    amberSoft = Color(0x47E8AA28), good = Color(0xFF2D8A57), raise = Color(0xFFFFFFFF), dark = false,
)

val DarkPalette = Palette(
    bg = Color(0xFF121212), side = Color(0xFF171717), line = Color(0xFF262626), fg = Color(0xFFE8E5DF), mute = Color(0xFF8D8981),
    faint = Color(0xFF55524D), accent = Color(0xFF7E9CFF), accentSoft = Color(0x1F7E9CFF), amber = Color(0xFFF0B43C),
    amberSoft = Color(0x42F0B43C), good = Color(0xFF5CC08A), raise = Color(0xFF1B1B1B), dark = true,
)

val LocalPalette = staticCompositionLocalOf { LightPalette }

object T {
    val c: Palette @Composable get() = LocalPalette.current
    fun serif(size: Number, weight: FontWeight = FontWeight.Normal) = TextStyle(fontFamily = FontFamily.Serif, fontSize = size.toFloat().sp, fontWeight = weight, lineHeight = (size.toFloat() * 1.45f).sp)
    fun sans(size: Number, weight: FontWeight = FontWeight.Normal) = TextStyle(fontFamily = FontFamily.SansSerif, fontSize = size.toFloat().sp, fontWeight = weight, lineHeight = (size.toFloat() * 1.35f).sp)
    fun mono(size: Number) = TextStyle(fontFamily = FontFamily.Monospace, fontSize = size.toFloat().sp)
}

@Composable
fun SmartTheme(content: @Composable () -> Unit) {
    val dark = when (de.bennimlr.smartaf.AppModel.themeMode) { "dark" -> true; "light" -> false; else -> isSystemInDarkTheme() }
    val p = if (dark) DarkPalette else LightPalette
    val scheme = if (p.dark) darkColorScheme(primary = p.accent, background = p.bg, surface = p.bg, onBackground = p.fg, onSurface = p.fg,
        surfaceVariant = p.side, onSurfaceVariant = p.mute, outline = p.line, secondaryContainer = p.accentSoft, onSecondaryContainer = p.fg,
        surfaceContainer = p.side, surfaceContainerHigh = p.raise, primaryContainer = p.accentSoft)
    else lightColorScheme(primary = p.accent, background = p.bg, surface = p.bg, onBackground = p.fg, onSurface = p.fg,
        surfaceVariant = p.side, onSurfaceVariant = p.mute, outline = p.line, secondaryContainer = p.accentSoft, onSecondaryContainer = p.fg,
        surfaceContainer = p.side, surfaceContainerHigh = p.raise, primaryContainer = p.accentSoft)
    val view = androidx.compose.ui.platform.LocalView.current
    if (!view.isInEditMode) androidx.compose.runtime.SideEffect {
        (view.context as? android.app.Activity)?.window?.let { w ->
            androidx.core.view.WindowCompat.getInsetsController(w, view).apply {
                isAppearanceLightStatusBars = !p.dark
                isAppearanceLightNavigationBars = !p.dark
            }
        }
    }
    CompositionLocalProvider(LocalPalette provides p) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
