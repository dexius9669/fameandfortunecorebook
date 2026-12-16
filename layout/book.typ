// Общие стили и служебные функции книжной вёрстки.
// Файл подключается в начало генерируемого .screen.typ / .print.typ.

#set document(
  title: "FAME & FORTUNE. Поиски Славы и Удачи",
  author: "@pcspeoplestoo",
)

// Геометрия страницы: зеркальные поля, книжный блок A4 в одну колонку.
// Колонтитулы и нумерация включаются в layout.lua после титула, выходных
// данных и оглавления, поэтому эти страницы остаются без колонтитулов.
#set page(
  paper: "a4",
  binding: left,
  margin: (
    inside: 24mm,
    outside: 20mm,
    top: 20mm,
    bottom: 24mm,
  ),
  numbering: none,
  header: none,
  footer: none,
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
  leading: 0.56em,
  spacing: 1.02em,
)

// ---------------------------------------------------------------------------
// Декоративные элементы (только типографика, без растровых украшений)
// ---------------------------------------------------------------------------

#let fnf-rule(width: 40mm, stroke: 0.5pt + black) = align(center, line(length: width, stroke: stroke))

#let fnf-ornament(width: 42mm) = align(center, {
  box(width: width, inset: (y: 0.9mm), grid(
    columns: (1fr, auto, 1fr),
    column-gutter: 2.2mm,
    align(horizon, line(length: 100%, stroke: 0.45pt + black)),
    rotate(45deg, square(size: 2.2pt, fill: black)),
    align(horizon, line(length: 100%, stroke: 0.45pt + black)),
  ))
})

// ---------------------------------------------------------------------------
// Заголовки
// ---------------------------------------------------------------------------

#show heading: set text(hyphenate: false)

#show heading.where(level: 1): it => block(
  above: 0pt,
  below: 0.75em,
  text(size: 24pt, weight: "bold", it.body),
)

// Заголовок крупного раздела / части / приложения открывает новую страницу
// (разрыв ставит filters/layout.lua) и получает сдержанную заставку.
#show heading.where(level: 2): it => block(width: 100%, above: 0pt, below: 1em)[
  #v(4.5mm)
  #align(center)[
    #fnf-ornament(width: 38mm)
    #v(5.5mm)
    #text(size: 22pt, weight: "bold", tracking: 0.01em, it.body)
    #v(4.5mm)
    #fnf-rule(width: 88mm, stroke: 0.45pt + black)
  ]
]

// Разделы внутри части. Sticky держит заголовок с первым блоком текста.
#show heading.where(level: 3): it => block(sticky: true, width: 100%, above: 1.55em, below: 1em)[
  #text(size: 15.5pt, weight: "bold", tracking: 0.005em, it.body)
]

// Карточки/пункты (бестиарий, заклинания, профессии): иерархия задаётся
// размером, насыщенностью и вертикальными отступами, без линеек.
#show heading.where(level: 4): it => block(sticky: true, width: 100%, above: 1.65em, below: 0.85em)[
  #text(size: 12.2pt, weight: "bold", tracking: 0.005em, it.body)
]

#show heading.where(level: 5): it => block(sticky: true, width: 100%, above: 1.45em, below: 0.8em)[
  #text(size: 11.2pt, weight: "bold", tracking: 0.004em, it.body)
]

// ---------------------------------------------------------------------------
// Основной набор
// ---------------------------------------------------------------------------

#set list(
  marker: text(fill: luma(25))[•],
  indent: 0.25em,
  body-indent: 0.5em,
  spacing: 0.65em,
)
#set enum(
  numbering: "1.",
  indent: 0.25em,
  body-indent: 0.55em,
  spacing: 0.65em,
)
#show list: set block(above: 0.45em, below: 0.85em)
#show enum: set block(above: 0.45em, below: 0.85em)

#show quote.where(block: true): it => block(
  width: 100%,
  above: 0.7em,
  below: 0.7em,
  inset: (left: 1.15em, right: 0.7em),
  stroke: (left: 0.5pt + luma(115)),
)[
  #set text(size: 10pt)
  #set par(justify: true, leading: 0.45em)
  #it.body
]

// Служебные блоки характеристик (бестиарий, чары, песни, руны).
#let fnf-stat(body) = block(
  width: 100%,
  above: 0.12em,
  below: 0.55em,
  breakable: false,
)[
  #set text(size: 9.3pt)
  #set par(justify: false, leading: 0.55em, spacing: 0.65em)
  #body
]

// Компактная вводная таблица умений (образование/профессии).
#let fnf-meta(body) = block(
  width: 100%,
  above: 0.1em,
  below: 0.7em,
)[
  #set text(size: 9.7pt)
  #set par(justify: true, leading: 0.5em, spacing: 0.66em)
  #show list: set block(above: 0em, below: 0em)
  #set list(marker: text(fill: luma(70))[•], indent: 0.15em, body-indent: 0.45em, spacing: 0.64em)
  #body
]

// Абзац-подводка не остаётся на предыдущей странице без своей таблицы.
#let fnf-keepnext(body) = block(sticky: true, width: 100%, body)

// ---------------------------------------------------------------------------
// Таблицы
// ---------------------------------------------------------------------------

#show table: set text(size: 9pt, hyphenate: false)
#show table: set par(justify: false, leading: 0.36em, spacing: 0.16em)
// Typst 0.15 не находит table.header как локализуемый элемент, поэтому
// show table.header не срабатывает; шапка — это ячейки строки y = 0.
#show table.cell.where(y: 0): set text(weight: "bold")
#set table.hline(stroke: 0.5pt + black)
#set table(
  inset: (x, y) => (left: 4pt, right: 4pt, top: 2.5pt, bottom: 2.5pt),
  fill: none,
  stroke: (x, y) => (
    left: none,
    right: none,
    top: none,
    bottom: if y > 0 { 0.2pt + luma(212) } else { none },
  ),
)

// Строка таблицы не разрывается между страницами; длинные таблицы
// переносятся по строкам с повтором шапки.
#show table.cell: set block(breakable: false)

// Внешние линейки таблицы: верхняя и нижняя, без заливки и вертикальной сетки.
// Ширина блока следует ширине таблицы: компактные таблицы центрируются
// вместе со своими линейками, полноширинные занимают всю полосу набора.
#show table: it => block(
  width: auto,
  stroke: (top: 0.7pt + black, bottom: 0.7pt + black),
  above: 0.75em,
  below: 0.85em,
  it,
)

#show figure.caption: set text(size: 9pt, style: "italic")

// Короткие таблицы остаются целиком на одной странице. Таблицы выше 62 мм
// могут переноситься на следующую страницу целыми строками с повтором
// шапки, чтобы не оставлять пустых полос.
#let fnf-table(body) = layout(size => {
  let table-height = measure(block(width: size.width, body), width: size.width).height
  let breakable = table-height > 62mm
  block(
    width: 100%,
    breakable: breakable,
    above: 0em,
    below: 0em,
    body,
  )
})

// Ссылки (цвет переопределяется в screen.typ / print.typ)
#show link: set text(fill: black)

// ---------------------------------------------------------------------------
// Титульный лист и выходные данные
// ---------------------------------------------------------------------------

#let fnf-titlepage(title, subtitle, tagline, credits) = {
  set align(center)
  set heading(outlined: false, bookmarked: false)
  show heading.where(level: 1): it => block(
    above: 0pt,
    below: 0pt,
    text(size: 33pt, weight: "bold", tracking: 0.035em, hyphenate: false, it.body),
  )
  show heading.where(level: 2): it => block(
    above: 0pt,
    below: 0pt,
    text(size: 19pt, weight: "regular", tracking: 0.03em, hyphenate: false, it.body),
  )
  block(width: 100%)[
    #v(34mm)
    #fnf-ornament(width: 44mm)
    #v(8mm)
    #title
    #v(2.5mm)
    #subtitle
    #v(5mm)
    #fnf-rule(width: 34mm)
    #v(4.5mm)
    #block(width: 92%)[
      #set par(justify: false, leading: 0.55em, spacing: 0.15em)
      #set text(size: 9.5pt)
      #tagline
    ]
    #v(42mm)
    #block(width: 78%)[
      #set align(center)
      #set par(justify: false, leading: 0.78em, spacing: 0.1em)
      #set text(size: 10pt)
      #show link: set text(fill: black)
      #credits
    ]
    #v(60mm)
    #fnf-ornament(width: 26mm)
  ]
}

// Выходные данные (лицензия) на обороте титула.
#let fnf-imprint(body) = {
  set align(left)
  set par(justify: true, leading: 0.55em, spacing: 0.45em)
  set text(size: 8.5pt)
  block(width: 100%)[
    #v(172mm)
    #fnf-rule(width: 28mm)
    #v(4.5mm)
    #block(width: 76%)[#body]
  ]
}

// ---------------------------------------------------------------------------
// Оглавление
// ---------------------------------------------------------------------------

#let fnf-toc() = {
  set heading(outlined: false, bookmarked: false)
  show link: set text(fill: black)
  align(center)[
    #v(7mm)
    #text(size: 24pt, weight: "bold", tracking: 0.01em)[Содержание]
    #v(3mm)
    #fnf-ornament(width: 34mm)
  ]
  v(6mm)
  set text(size: 9.5pt)
  set outline(indent: 1.35em)
  set outline.entry(fill: repeat(gap: 0.3em, text(fill: luma(135))[.]))
  show outline.entry.where(level: 2): set text(size: 10.5pt, weight: "bold")
  show outline.entry.where(level: 2): set block(above: 1.15em)
  outline(title: none, depth: 3)
}

// ---------------------------------------------------------------------------
// Колонтитулы книжного блока
// ---------------------------------------------------------------------------

#let fnf-header = context {
  let physical = here().page()
  let hs2 = query(heading.where(level: 2).before(here())).filter(h => h.outlined)
  let next2 = query(heading.where(level: 2).after(here())).filter(h => h.outlined)
  let opening = next2.len() > 0 and next2.first().location().page() == physical
  if not opening and hs2.len() > 0 {
    let current2 = hs2.last()
    let current2page = current2.location().page()
    let hs3 = query(heading.where(level: 3).before(here())).filter(h => h.outlined and h.location().page() >= current2page)
    let recto = if hs3.len() > 0 { hs3.last().body } else { current2.body }
    let verso = [Поиски Славы и Удачи]
    let title = if calc.odd(physical) { recto } else { verso }
    align(center)[
      #set text(size: 7.6pt, tracking: 0.07em, fill: luma(45))
      #title
      #v(1.6mm)
      #line(length: 100%, stroke: 0.3pt + luma(125))
    ]
  }
}

#let fnf-footer = context {
  align(center, text(size: 8.8pt, fill: luma(20), counter(page).display()))
}

// ---------------------------------------------------------------------------
// Иллюстрации (механизм сохранён; реестр illustrations.yaml сейчас пуст)
// ---------------------------------------------------------------------------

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
