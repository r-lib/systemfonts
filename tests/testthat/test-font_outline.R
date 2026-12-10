# R's nativeRaster layout is row-major (top row first), stored as signed 32-bit
# ints where R_RGBA(0, 0, 0, 128) (0x80000000) collides with NA_integer_
raster_ink <- function(r) {
  px <- as.integer(r)
  matrix(is.na(px) | px != 0L, nrow(r), ncol(r), byrow = TRUE)
}

test_that("glyph_raster() writes nativeRaster pixels in row-major order", {
  font_file <- system.file("unfont.ttf", package = "systemfonts")
  # Glyph 0 (.notdef) in unfont.ttf is a tall, hollow rectangle
  r <- glyph_raster(0L, font_file, 0L, size = 24, res = 72)[[1]]

  expect_s3_class(r, "nativeRaster")
  expect_identical(attr(r, "channels"), 4L)
  expect_gt(nrow(r), ncol(r))

  m <- raster_ink(r)
  expect_all_true(m[1L, ])
  expect_all_true(m[nrow(m), ])
  expect_all_true(m[, 1L])
  expect_all_true(m[, ncol(m)])
  expect_false(m[nrow(m) %/% 2L, ncol(m) %/% 2L])
})

test_that("glyph_raster() preserves orientation of asymmetric glyphs", {
  skip_if(nrow(system_fonts()) == 0L, "No system fonts available")

  font <- font_info("sans")
  g <- glyph_info("L", path = font$path, index = font$index)
  skip_if(g$index == 0L, "Default sans font lacks glyph for 'L'")

  r <- glyph_raster(g$index, font$path, font$index, size = 24, res = 72)[[1]]
  m <- raster_ink(r)

  top <- seq_len(nrow(m) %/% 2L)
  bot <- seq(nrow(m) - nrow(m) %/% 2L + 1L, nrow(m))
  left <- seq_len(ncol(m) %/% 2L)
  right <- seq(ncol(m) - ncol(m) %/% 2L + 1L, ncol(m))

  # For an upright 'L', the top-right quadrant has the least ink; transposition,
  # flips, and column-major scrambling all violate this
  tr <- sum(m[top, right])
  expect_lt(tr, sum(m[top, left]))
  expect_lt(tr, sum(m[bot, left]))
  expect_lt(tr, sum(m[bot, right]))
})
