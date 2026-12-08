package at.bennimlr.smartaf.ui.pages

import androidx.compose.runtime.Composable
import at.bennimlr.smartaf.ui.Page

/** Zeigt die oberste geöffnete Seite. */
@Composable
fun PageHost(page: Page) {
    when (page) {
        Page.Settings -> SettingsPage()
        is Page.Story -> StoryPage(page)
        is Page.Category -> CategoryPage(page)
        Page.People -> PeoplePage()
        is Page.PackPage -> PackPage(page)
        Page.PastePack -> PastePackPage()
        is Page.Reader -> at.bennimlr.smartaf.reader.ReaderPage(page)
    }
}
