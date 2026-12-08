package at.bennimlr.smartaf.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

/** Design-Tokens wie in der Mac-App (Theme.swift): ruhiger Zeitungs-Look, Hell/Dunkel folgt dem System. */
@Immutable
data class SmartColors(
    val bg: Color,
    val bar: Color,
    val line: Color,
    val fg: Color,
    val mute: Color,
    val faint: Color,
    val accent: Color,
    val accentSoft: Color,
    /** Nur für Markierungen und Eilmeldungen */
    val amber: Color,
    val amberSoft: Color,
    /** Text in Bernstein auf hellem Grund (lesbar) */
    val amberText: Color,
    val good: Color,
    val raise: Color,
    val field: Color,
)

val LightColors = SmartColors(
    bg = Color(0xFFFAF9F6), bar = Color(0xFFF4F2EE), line = Color(0xFFE6E2DA), fg = Color(0xFF1D1C1A),
    mute = Color(0xFF6B665E), faint = Color(0xFFA9A49B), accent = Color(0xFF2E56C9), accentSoft = Color(0x142E56C9),
    amber = Color(0xFFC98A0E), amberSoft = Color(0x42E8AA28), amberText = Color(0xFF946300), good = Color(0xFF2D8A57),
    raise = Color(0xFFFFFFFF), field = Color(0xFFF0EDE7),
)

val DarkColors = SmartColors(
    bg = Color(0xFF131312), bar = Color(0xFF181817), line = Color(0xFF2A2927), fg = Color(0xFFE8E5DF),
    mute = Color(0xFF9A958C), faint = Color(0xFF5C5953), accent = Color(0xFF86A2FF), accentSoft = Color(0x2486A2FF),
    amber = Color(0xFFEBB24A), amberSoft = Color(0x3DEBB24A), amberText = Color(0xFFEBB24A), good = Color(0xFF5CC08A),
    raise = Color(0xFF1A1A19), field = Color(0xFF1F1F1D),
)

val LocalSmartColors = staticCompositionLocalOf { LightColors }

/** Kurzer Zugriff: `C.accent` usw. */
val C: SmartColors @Composable get() = LocalSmartColors.current

/** Lesetext und Überschriften in Serifenschrift, Bedienelemente ohne Serifen. */
val Serif = FontFamily.Serif

private fun typography(c: SmartColors) = Typography(
    displaySmall = TextStyle(fontFamily = Serif, fontWeight = FontWeight.SemiBold, fontSize = 32.sp, lineHeight = 36.sp, color = c.fg),
    headlineMedium = TextStyle(fontFamily = Serif, fontWeight = FontWeight.SemiBold, fontSize = 26.sp, lineHeight = 32.sp, color = c.fg),
    headlineSmall = TextStyle(fontFamily = Serif, fontWeight = FontWeight.SemiBold, fontSize = 21.sp, lineHeight = 27.sp, color = c.fg),
    titleLarge = TextStyle(fontFamily = Serif, fontWeight = FontWeight.SemiBold, fontSize = 19.sp, lineHeight = 25.sp, color = c.fg),
    titleMedium = TextStyle(fontFamily = Serif, fontWeight = FontWeight.SemiBold, fontSize = 16.sp, lineHeight = 21.sp, color = c.fg),
    titleSmall = TextStyle(fontFamily = Serif, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 18.sp, color = c.fg),
    bodyLarge = TextStyle(fontFamily = Serif, fontSize = 18.sp, lineHeight = 28.sp, color = c.fg),
    bodyMedium = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = c.fg),
    bodySmall = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = c.mute),
    labelLarge = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 14.sp),
    labelMedium = TextStyle(fontWeight = FontWeight.Medium, fontSize = 12.5.sp),
    labelSmall = TextStyle(fontWeight = FontWeight.SemiBold, fontSize = 11.sp, letterSpacing = 0.8.sp),
)

@Composable
fun SmartAFTheme(forceDark: Boolean = false, content: @Composable () -> Unit) {
    val dark = forceDark || isSystemInDarkTheme()
    val c = if (dark) DarkColors else LightColors
    val scheme = if (dark) {
        darkColorScheme(
            primary = c.accent, onPrimary = Color.Black, background = c.bg, onBackground = c.fg, surface = c.bg,
            onSurface = c.fg, surfaceVariant = c.field, onSurfaceVariant = c.mute, outline = c.line,
            outlineVariant = c.line, secondaryContainer = c.accentSoft, onSecondaryContainer = c.fg,
            surfaceContainer = c.bar, surfaceContainerLow = c.raise, surfaceContainerHigh = c.raise,
        )
    } else {
        lightColorScheme(
            primary = c.accent, onPrimary = Color.White, background = c.bg, onBackground = c.fg, surface = c.bg,
            onSurface = c.fg, surfaceVariant = c.field, onSurfaceVariant = c.mute, outline = c.line,
            outlineVariant = c.line, secondaryContainer = c.accentSoft, onSecondaryContainer = c.fg,
            surfaceContainer = c.bar, surfaceContainerLow = c.raise, surfaceContainerHigh = c.raise,
        )
    }
    CompositionLocalProvider(LocalSmartColors provides c) {
        MaterialTheme(colorScheme = scheme, typography = typography(c), content = content)
    }
}
