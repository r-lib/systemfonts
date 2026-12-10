test_that("glyph_outline() returns unhinted outlines", {
  font_file <- system.file("unfont.ttf", package = "systemfonts")
  skip_if(font_file == "", "Bundled test font is not available")

  at_8 <- glyph_outline(0L, font_file, 0L, size = 8)
  at_12 <- glyph_outline(0L, font_file, 0L, size = 12)

  expect_gt(nrow(at_8), 0)
  expect_equal(nrow(at_12), nrow(at_8))
  # Unhinted outlines scale linearly with `size`. Hinting grid-fits each size
  # separately, so its coordinates break this relation.
  expect_lt(max(abs(at_12$x - at_8$x * 1.5)), 0.05)
  expect_lt(max(abs(at_12$y - at_8$y * 1.5)), 0.05)
})
