// Общие стили и служебные функции книжной вёрстки.
// Файл подключается в начало генерируемого .screen.typ / .print.typ.

#set document(
  title: "FAME & FORTUNE. Поиски Славы и Удачи",
  author: "@pcspeoplestoo",
)

#set page(
  paper: "a4",
  binding: left,
  margin: (
    inside: 23mm,
    outside: 17mm,
    top: 18mm,
    bottom: 22mm,
  ),
  numbering: "1",
  supplement: [с.],
  header: context {
    let p = here().page()
    if p > 1 {
      let next_hs = query(heading.where(level: 2).after(here())).filter(h => h.outlined)
      // На странице открытия части заголовок уже стоит вверху — колонтитул не нужен.
      if not (next_hs.len() > 0 and next_hs.first().location().page() == here().page()) {
        let prev = query(heading.where(level: 2).before(here())).filter(h => h.outlined)
        if prev.len() > 0 {
          align(center, text(size: 8pt, fill: luma(90), prev.last().body))
        }
      }
    }
  },
  footer: context {
    let p = here().page()
    if p > 1 {
      align(center, text(size: 9pt, str(p)))
    }
  },
)

#set text(
  font: (
    "Noto Serif",
    "Noto Sans Math",
    "Noto Sans Runic",
    "Noto Sans Arabic",
  ),
  size: 11pt,
  lang: "ru",
  hyphenate: true,
  fill: black,
)

#set par(
  justify: true,
  leading: 0.45em,
  spacing: 0.65em,
)

// Заголовки
#show heading.where(level: 1): it => block(
  above: 0em,
  below: 0.7em,
  text(size: 24pt, weight: "bold", hyphenate: false, it.body),
)
#show heading.where(level: 2): it => block(
  above: 2.2em,
  below: 1.1em,
  text(size: 24pt, weight: "bold", hyphenate: false, it.body),
)
#show heading.where(level: 3): it => block(
  above: 1.4em,
  below: 0.55em,
  text(size: 16pt, weight: "bold", hyphenate: false, it.body),
)
#show heading.where(level: 4): it => block(
  above: 1.05em,
  below: 0.45em,
  text(size: 12.5pt, weight: "bold", hyphenate: false, it.body),
)
#show heading.where(level: 5): it => block(
  above: 0.85em,
  below: 0.35em,
  text(size: 10.5pt, weight: "bold", hyphenate: false, it.body),
)

// Таблицы
#show table: set text(size: 9pt, hyphenate: false)
#show table: set par(justify: false)
#set table(
  inset: 3pt,
  stroke: none,
  fill: (x, y) => if y == 0 {
    luma(215)
  } else if calc.odd(y) {
    luma(245)
  } else {
    white
  },
)
#show figure.caption: set text(size: 9pt, style: "italic")

// Ссылки (цвет переопределяется в screen.typ / print.typ)
#show link: underline

// Титульный блок
#let frontmatter(body) = {
  set heading(outlined: false)
  set align(center)
  set par(justify: false, leading: 0.7em, spacing: 0.85em)
  show heading.where(level: 1): it => block(
    above: 0em,
    below: 0.25em,
    text(size: 30pt, weight: "bold", hyphenate: false, it.body),
  )
  show heading.where(level: 2): it => block(
    above: 0.25em,
    below: 1.3em,
    text(size: 18pt, weight: "regular", hyphenate: false, it.body),
  )
  block(width: 100%)[
    #v(25mm)
    #body
  ]
}

// Выходные данные (лицензия) мелким шрифтом внизу титульного листа
#let license(body) = {
  set text(size: 8.5pt)
  set par(justify: true, leading: 0.5em)
  align(center, block(width: 85%, above: 30mm)[#body])
}

// Заголовок и следующие за ним абзацы вместе с первой таблицей раздела:
// держим группой на одной странице, если она помещается; если группа выше
// страницы (например, с таблицей выше полосы), начинаем её с новой страницы,
// чтобы заголовок всё равно оказался над таблицей.
#let fnf-keep(body) = context {
  let group-height = measure(block(width: 170mm, body), width: 170mm).height
  if group-height <= 252mm {
    block(width: 100%, breakable: false, body)
  } else {
    pagebreak(weak: true)
    block(width: 100%, breakable: true, body)
  }
}

// Таблица: целиком на одной странице; разрыв между страницами разрешён
// только если таблица физически выше полосы набора (257 мм).
#let fnf-table(body) = layout(size => {
  let table-height = measure(block(width: size.width, body), width: size.width).height
  let fits-page = table-height <= 252mm
  block(
    width: 100%,
    breakable: not fits-page,
    above: 0.6em,
    below: 0.8em,
    body,
  )
})

// Автоматическое оглавление (одна колонка)
#let fnf-toc() = {
  set heading(outlined: false)
  align(center, text(size: 24pt, weight: "bold")[Содержание])
  v(1em)
  set text(size: 10pt)
  set par(justify: false, leading: 0.55em, spacing: 0.35em)
  show outline.entry: set block(above: 0.35em, below: 0.35em)
  outline(title: none, depth: 3)
}

// Полностраничная иллюстрация (на отдельной странице, без колонтитулов)
#let fnf-break-page(path, width: 100%, caption: none) = {
  pagebreak(weak: true)
  page(header: none, footer: none)[
    #align(center + horizon)[
      #block(width: 100%)[
        #set align(center)
        #image(path, width: width)
        #if caption != none {
          v(0.5em)
          text(size: 9pt, style: "italic", caption)
        }
      ]
    ]
  ]
  pagebreak(weak: true)
}

// Иллюстрация на всю ширину полосы в потоке
#let fnf-break-wide(path, width: 100%, caption: none) = {
  block(width: 100%, above: 0.8em, below: 0.8em, breakable: true)[
    #align(center)[
      #image(path, width: width)
      #if caption != none {
        v(0.35em)
        text(size: 9pt, style: "italic", caption)
      }
    ]
  ]
}

// Иллюстрация в пределах колонки
#let fnf-illustration-column(path, width: 70%, caption: none) = {
  block(above: 0.6em, below: 0.7em)[
    #align(center)[
      #image(path, width: width)
      #if caption != none {
        v(0.3em)
        text(size: 8.5pt, style: "italic", caption)
      }
    ]
  ]
}

// Обложка для экранной версии (полный формат A4, без полей и колонтитулов)
#let fnf-cover-page() = {
  page(
    margin: 0pt,
    header: none,
    footer: none,
    numbering: none,
  )[
    #image("assets/cover/Cover.jpg", width: 100%, height: 100%, fit: "cover")
  ]
}
