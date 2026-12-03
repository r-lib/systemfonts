context("Font Matching")

sysname <- tolower(Sys.info()[["sysname"]])
font <- switch(
  sysname,
  darwin = "Helvetica",
  linux = "DejaVuSans",
  freebsd = "DejaVuSans",
  windows = "arial"
)

test_that("Font files can be found", {
  font_path <- match_fonts("sans")$path

  expect_true(file.exists(font_path))

  skip_if_not(sysname %in% c("mac", "windows")) # Not deterministic if not
  expect_equal(tools::file_path_sans_ext(basename(font_path)), font)
})

test_that("Default font is correct", {
  font_path <- match_fonts("sans")$path

  expect_true(file.exists(font_path))

  skip_if_not(sysname %in% c("mac", "windows")) # Not deterministic if not
  expect_equal(tools::file_path_sans_ext(basename(font_path)), font)
})

# Build a self-contained fontconfig setup using copies of unfont.ttf whose
# scanned family (and optional width) metadata is overridden via target="scan".
# Unknown families fall back to "Test Sans", while "symbol" prefers
# "Test Symbol", so each candidate and fallback path maps to a distinct file.
local_fontconfig <- function(fonts = list(), env = parent.frame()) {
  dir <- withr::local_tempdir(pattern = "sf_fc_", .local_envir = env)
  font_dir <- file.path(dir, "fonts")
  cache_dir <- file.path(dir, "cache")
  dir.create(font_dir)
  dir.create(cache_dir)

  unfont <- system.file("unfont.ttf", package = "systemfonts")
  scan_rules <- character()
  for (fn in names(fonts)) {
    spec <- fonts[[fn]]
    file.copy(unfont, file.path(font_dir, fn))
    edits <- sprintf(
      '    <edit name="family" mode="assign"><string>%s</string></edit>',
      spec$family
    )
    if (!is.null(spec$width)) {
      edits <- c(
        edits,
        sprintf(
          '    <edit name="width" mode="assign"><int>%d</int></edit>',
          spec$width
        )
      )
    }
    scan_rules <- c(
      scan_rules,
      '  <match target="scan">',
      sprintf(
        '    <test name="file" compare="contains"><string>%s</string></test>',
        fn
      ),
      edits,
      '  </match>'
    )
  }

  conf <- file.path(dir, "fonts.conf")
  writeLines(
    c(
      '<?xml version="1.0"?>',
      '<fontconfig>',
      sprintf('  <dir>%s</dir>', font_dir),
      sprintf('  <cachedir>%s</cachedir>', cache_dir),
      scan_rules,
      '  <alias>',
      '    <family>symbol</family>',
      '    <prefer><family>Test Symbol</family></prefer>',
      '  </alias>',
      '  <match target="pattern">',
      '    <test qual="all" name="family" compare="not_eq"><string>symbol</string></test>',
      '    <edit name="family" mode="append_last"><string>Test Sans</string></edit>',
      '  </match>',
      '</fontconfig>'
    ),
    conf
  )

  # Restore FONTCONFIG_FILE before clearing test local fonts, re-scanning
  # automatic local fonts, and resetting fontconfig on exit (LIFO order)
  withr::defer(
    {
      suppressMessages(clear_local_fonts())
      scan_local_fonts()
      reset_font_cache()
    },
    envir = env
  )
  withr::local_envvar(c(FONTCONFIG_FILE = conf), .local_envir = env)
  suppressMessages(clear_local_fonts())
  reset_font_cache()
  invisible(conf)
}

test_that("Linux symbol and math aliases prefer first installed candidate", {
  skip_on_os(c("windows", "mac"))

  local_fontconfig(list(
    sf_sans.ttf = list(family = "Test Sans"),
    sf_stdsym.ttf = list(family = "Test Symbol"),
    sf_dejavu.ttf = list(family = "DejaVu Sans"),
    sf_opensym.ttf = list(family = "OpenSymbol"),
    sf_symbola.ttf = list(family = "Symbola", width = 87L),
    sf_stix.ttf = list(family = "STIX Two Math"),
    sf_lmmath.ttf = list(family = "Latin Modern Math"),
    sf_termes.ttf = list(family = "TeX Gyre Termes Math")
  ))

  expect_equal(basename(match_fonts("symbol")$path), "sf_dejavu.ttf")
  expect_equal(basename(match_fonts("math")$path), "sf_stix.ttf")
})

test_that("Linux symbol and math aliases probe past missing first candidates", {
  skip_on_os(c("windows", "mac"))

  local_fontconfig(list(
    sf_sans.ttf = list(family = "Test Sans"),
    sf_stdsym.ttf = list(family = "Test Symbol"),
    sf_opensym.ttf = list(family = "OpenSymbol"),
    sf_symbola.ttf = list(family = "Symbola", width = 87L),
    sf_lmmath.ttf = list(family = "Latin Modern Math"),
    sf_termes.ttf = list(family = "TeX Gyre Termes Math")
  ))

  expect_equal(basename(match_fonts("symbol")$path), "sf_opensym.ttf")
  expect_equal(basename(match_fonts("math")$path), "sf_lmmath.ttf")
})

test_that("Linux symbol and math aliases reach last preferred candidate", {
  skip_on_os(c("windows", "mac"))

  # Symbola ships with FC_WIDTH_SEMICONDENSED (87) rather than normal (100)
  local_fontconfig(list(
    sf_sans.ttf = list(family = "Test Sans"),
    sf_stdsym.ttf = list(family = "Test Symbol"),
    sf_symbola.ttf = list(family = "Symbola", width = 87L),
    sf_termes.ttf = list(family = "TeX Gyre Termes Math")
  ))

  expect_equal(basename(match_fonts("symbol")$path), "sf_symbola.ttf")
  expect_equal(basename(match_fonts("math")$path), "sf_termes.ttf")
})

test_that("Linux symbol and math aliases fall back to fontconfig symbol rule", {
  skip_on_os(c("windows", "mac"))

  local_fontconfig(list(
    sf_sans.ttf = list(family = "Test Sans"),
    sf_stdsym.ttf = list(family = "Test Symbol")
  ))

  expect_equal(basename(match_fonts("symbol")$path), "sf_stdsym.ttf")
  expect_equal(basename(match_fonts("math")$path), "sf_stdsym.ttf")
})

test_that("Linux math alias falls back to resolved symbol font when math fonts are absent", {
  skip_on_os(c("windows", "mac"))

  local_fontconfig(list(
    sf_sans.ttf = list(family = "Test Sans"),
    sf_stdsym.ttf = list(family = "Test Symbol"),
    sf_dejavu.ttf = list(family = "DejaVu Sans")
  ))

  expect_equal(basename(match_fonts("math")$path), "sf_dejavu.ttf")
  expect_equal(basename(match_fonts("symbol")$path), "sf_dejavu.ttf")
})

test_that("Linux symbol and math aliases fall back to unfont when no fonts exist", {
  skip_on_os(c("windows", "mac"))

  warn_env <- systemfonts:::warn_env
  prev_warned <- warn_env$warned
  withr::defer(warn_env$warned <- prev_warned)
  warn_env$warned <- FALSE

  local_fontconfig(list())

  expect_warning(
    res <- match_fonts(c("symbol", "math")),
    "No fonts detected"
  )
  expect_equal(basename(res$path), c("unfont.ttf", "unfont.ttf"))
})

test_that("Linux preferred alias cache updates with local fonts", {
  skip_on_os(c("windows", "mac"))

  candidates <- c("DejaVu Sans", "OpenSymbol", "Symbola")
  sf <- system_fonts()
  sf <- sf[
    tolower(sf$family) %in% tolower(candidates) & file.exists(sf$path),
    ,
    drop = FALSE
  ]
  skip_if(nrow(sf) == 0L, "No preferred symbol font installed on system")
  # Verify with FreeType (used by add_fonts()), since Linux system_fonts()
  # reports oblique faces as italic = FALSE while FreeType marks them italic
  fi <- font_info(path = sf$path, index = sf$index)
  fi <- fi[
    tolower(fi$family) %in% tolower(candidates) &
      fi$weight %in% "normal" &
      !fi$italic,
    ,
    drop = FALSE
  ]
  idx <- match(tolower(candidates), tolower(fi$family))
  idx <- idx[!is.na(idx)]
  skip_if(length(idx) == 0L, "No preferred symbol font installed on system")
  sym_path <- fi$path[idx[1L]]

  local_fontconfig(list(
    sf_sans.ttf = list(family = "Test Sans"),
    sf_stdsym.ttf = list(family = "Test Symbol")
  ))

  expect_equal(basename(match_fonts("symbol")$path), "sf_stdsym.ttf")
  expect_equal(basename(match_fonts("math")$path), "sf_stdsym.ttf")

  add_fonts(sym_path)
  expect_equal(
    normalizePath(match_fonts("symbol")$path),
    normalizePath(sym_path)
  )
  expect_equal(
    normalizePath(match_fonts("math")$path),
    normalizePath(sym_path)
  )

  suppressMessages(clear_local_fonts())
  expect_equal(basename(match_fonts("symbol")$path), "sf_stdsym.ttf")
  expect_equal(basename(match_fonts("math")$path), "sf_stdsym.ttf")
})
