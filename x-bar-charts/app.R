library(shiny)
library(later)


# ==========================================
# WECO RULE CHECKING
# ==========================================

checkRules <- function(z) {

  N <- length(z)

  flagged <- rep(FALSE, N)
  rules <- integer(0)

  if (N == 0) {
    return(list(flagged = flagged, rules = rules))
  }

  # Rule 1: One point beyond 3 sigma

  idx <- which(abs(z) > 3)

  if (length(idx) > 0) {
    flagged[idx] <- TRUE
    rules <- c(rules, 1)
  }

  # Rule 2: Two of three beyond 2 sigma

  if (N >= 3) {

    for (i in 3:N) {

      w <- (i - 2):i

      high <- w[z[w] > 2]
      low <- w[z[w] < -2]

      if (length(high) >= 2) {
        flagged[high] <- TRUE
        rules <- c(rules, 2)
      }

      if (length(low) >= 2) {
        flagged[low] <- TRUE
        rules <- c(rules, 2)
      }

    }

  }

  # Rule 3: Four of five beyond 1 sigma

  if (N >= 5) {

    for (i in 5:N) {

      w <- (i - 4):i

      high <- w[z[w] > 1]
      low <- w[z[w] < -1]

      if (length(high) >= 4) {
        flagged[high] <- TRUE
        rules <- c(rules, 3)
      }

      if (length(low) >= 4) {
        flagged[low] <- TRUE
        rules <- c(rules, 3)
      }

    }

  }

  # Rule 4: Eight consecutive points
  # on the same side of the centre line

  if (N >= 8) {

    for (i in 8:N) {

      w <- (i - 7):i

      if (all(z[w] > 0) || all(z[w] < 0)) {

        flagged[w] <- TRUE
        rules <- c(rules, 4)

      }

    }

  }

  list(
    flagged = flagged,
    rules = sort(unique(rules))
  )

}


# ==========================================
# EXAM QUESTION GENERATOR
# ==========================================

generateExamSamples <- function(N, mu, se) {

  # Randomly choose between:
  # 1. A shift in the process mean
  # 2. An increase in the standard error

  scenario <- sample(
    c("meanShift", "varianceIncrease"),
    size = 1
  )

  # Initially generate all sample means
  # from the original sampling distribution

  means <- rnorm(
    N,
    mean = mu,
    sd = se
  )


  # ----------------------------------------
  # SCENARIO 1: SHIFT IN PROCESS MEAN
  # ----------------------------------------

  if (scenario == "meanShift" && N >= 3) {

    # Randomly choose +1 or -1 standard error

    direction <- sample(
      c(-1, 1),
      size = 1
    )

    newMean <- mu + direction * se

    # Generate samples 3 onwards
    # using the shifted mean

    means[3:N] <- rnorm(
      N - 2,
      mean = newMean,
      sd = se
    )

  }


  # ----------------------------------------
  # SCENARIO 2: INCREASED VARIABILITY
  # ----------------------------------------

  if (scenario == "varianceIncrease" && N >= 6) {

    # Increase standard error by factor 1.8

    newSE <- 1.8 * se

    # Generate samples 6 onwards
    # using the increased standard error

    means[6:N] <- rnorm(
      N - 5,
      mean = mu,
      sd = newSE
    )

  }


  return(means)

}


# ==========================================
# USER INTERFACE
# ==========================================

ui <- fluidPage(

  tags$head(

    tags$style(HTML("

      body {
        background-color: white;
      }

      .well {
        background-color: white;
        border: none;
        box-shadow: none;
        padding-left: 0;
      }

      .status-box {
        padding: 12px;
        margin-top: 10px;
        border-radius: 5px;
        font-weight: bold;
      }

      .in-control {
        background-color: #d4edda;
        color: #155724;
      }

      .out-control {
        background-color: #f8d7da;
        color: #721c24;
      }

      .waiting {
        background-color: #eeeeee;
        color: #444444;
      }

    "))

  ),

  titlePanel("X-bar Control Chart"),

  sidebarLayout(

    sidebarPanel(

      h4("Population Parameters"),

      numericInput(
        "mu",
        "Population Mean:",
        value = 100
      ),

      numericInput(
        "sigma",
        "Population Standard Deviation:",
        value = 15,
        min = 0.01
      ),

      numericInput(
        "n",
        "Sample Size:",
        value = 25,
        min = 1,
        step = 1
      ),

      numericInput(
        "numSamples",
        "Number of Samples:",
        value = 30,
        min = 1,
        max = 1000,
        step = 1
      ),

      actionButton(
        "generate",
        "Generate Samples",
        class = "btn-primary"
      ),

      actionButton(
        "reset",
        "Reset Chart"
      ),

      actionButton(
        "pause",
        "Pause",
        class = "btn-warning"
      ),

      br(),
      br(),

      checkboxInput(
        "examMode",
        "Exam Question",
        FALSE
      ),

      hr(),

      h4("Chart Options"),

      checkboxInput(
        "showMean",
        "Show Centre Line",
        TRUE
      ),

      checkboxInput(
        "show3",
        "Show 3-Sigma Limits",
        TRUE
      ),

      checkboxInput(
        "show2",
        "Show 2-Sigma Lines",
        FALSE
      ),

      checkboxInput(
        "show1",
        "Show 1-Sigma Lines",
        FALSE
      ),

      checkboxInput(
        "showValues",
        "Show Numerical Values",
        TRUE
      ),

      hr(),

      h4("Statistical Control"),

      checkboxInput(
        "stopOutOfControl",
        "Stop When Out of Control",
        value = TRUE
      ),

      checkboxInput(
        "weco",
        "WECO Rule Check",
        FALSE
      ),

      uiOutput("wecoStatus")

    ),

    mainPanel(

      plotOutput(
        "samplePlot",
        height = "750px",
        width = "100%"
      )

    )

  )

)


# ==========================================
# SERVER
# ==========================================

server <- function(input, output, session) {

  samples <- reactiveVal(numeric(0))
  shown <- reactiveVal(0)
  running <- reactiveVal(FALSE)
  paused <- reactiveVal(FALSE)
  animationToken <- reactiveVal(0)


  # ----------------------------------------
  # PARAMETERS
  # ----------------------------------------

  parameters <- reactive({

    req(
      input$mu,
      input$sigma,
      input$n,
      input$numSamples
    )

    validate(

      need(
        is.finite(input$mu),
        "Enter a valid population mean."
      ),

      need(
        is.finite(input$sigma) &&
          input$sigma > 0,
        "Standard deviation must be positive."
      ),

      need(
        is.finite(input$n) &&
          input$n >= 1 &&
          input$n == floor(input$n),
        "Sample size must be a positive integer."
      ),

      need(
        is.finite(input$numSamples) &&
          input$numSamples >= 1 &&
          input$numSamples <= 1000 &&
          input$numSamples == floor(input$numSamples),
        "Number of samples must be between 1 and 1000."
      )

    )

    list(
      mu = input$mu,
      sigma = input$sigma,
      n = input$n,
      numSamples = input$numSamples,
      se = input$sigma / sqrt(input$n)
    )

  })


  # ----------------------------------------
  # STOP ANIMATION
  # ----------------------------------------

  stopAnimation <- function() {

    running(FALSE)

    animationToken(
      isolate(animationToken()) + 1
    )

  }


  # ==========================================
  # ANIMATION FUNCTION
  # ==========================================

  animateSample <- function(token, k, total, delay) {

    later::later(function() {

      # Ignore callbacks from previous animations

      if (isolate(animationToken()) != token) {
        return()
      }

      if (!isTRUE(isolate(running()))) {
        return()
      }

      # Do not advance while paused

      if (isTRUE(isolate(paused()))) {
        return()
      }

      # Plot the next sample

      shown(k)


      # ======================================
      # AUTOMATIC WECO STOP
      # ======================================

      # Only stop automatically when
      # Exam Question mode is OFF.

      if (isTRUE(isolate(input$stopOutOfControl))) {

        p <- isolate(parameters())

        x <- isolate(samples())[seq_len(k)]

        # Convert sample means to Z-scores

        z <- (x - p$mu) / p$se

        # Check all four WECO rules

        result <- checkRules(z)

        # Stop if any rule has been violated

        if (length(result$rules) > 0) {

          running(FALSE)

          return()

        }

      }


      # ======================================
      # END OF SAMPLING
      # ======================================

      if (k >= total) {

        running(FALSE)

        return()

      }


      # ======================================
      # ANIMATION TIMING
      # ======================================

      # Remaining samples appear over
      # approximately four seconds,
      # with exponentially decreasing delays.

      rates <- exp(
        -2.5 * (0:(total - 2)) /
          max(1, total - 1)
      )

      nextDelay <- 4 * rates[k] / sum(rates)


      animateSample(
        token,
        k + 1,
        total,
        nextDelay
      )

    }, delay)

  }

  # ==========================================
  # PAUSE / RESUME
  # ==========================================

  observeEvent(input$pause, {

    if (!isTRUE(isolate(running()))) {
      return()
    }

    if (!isTRUE(isolate(paused()))) {

      # PAUSE

      paused(TRUE)

      # Invalidate the scheduled animation
      animationToken(
        isolate(animationToken()) + 1
      )

      updateActionButton(
        session,
        "pause",
        label = "Resume"
      )

    } else {

      # RESUME

      paused(FALSE)

      token <- isolate(animationToken())

      k <- isolate(shown())
      total <- length(isolate(samples()))

      if (k < total) {

        rates <- exp(
          -2.5 * (0:(total - 2)) / max(1, total - 1)
        )

        nextDelay <- if (k == 0) {
          1
        } else {
          4 * rates[k] / sum(rates)
        }

        animateSample(
          token,
          k + 1,
          total,
          nextDelay
        )

      }

      updateActionButton(
        session,
        "pause",
        label = "Pause"
      )

    }

  })

  # ----------------------------------------
  # GENERATE SAMPLES
  # ----------------------------------------

  observeEvent(input$generate, {

    p <- parameters()

    stopAnimation()

    paused(FALSE)

    updateActionButton(
      session,
      "pause",
      label = "Pause"
    )

    if (isTRUE(input$examMode)) {

      newSamples <- generateExamSamples(
        p$numSamples,
        p$mu,
        p$se
      )

    } else {

      newSamples <- rnorm(
        p$numSamples,
        mean = p$mu,
        sd = p$se
      )

    }

    samples(newSamples)

    shown(0)

    running(TRUE)

    token <- isolate(animationToken())

    # First point appears after one second

    animateSample(
      token = token,
      k = 1,
      total = length(newSamples),
      delay = 1
    )

  })


  # ----------------------------------------
  # RESET CHART
  # ----------------------------------------

  observeEvent(input$reset, {

    stopAnimation()

    samples(numeric(0))

    shown(0)

  })


  # ----------------------------------------
  # RESET WHEN PARAMETERS CHANGE
  # ----------------------------------------

  observeEvent(

    list(
      input$mu,
      input$sigma,
      input$n,
      input$numSamples
    ),

    {

      stopAnimation()

      samples(numeric(0))

      shown(0)

    },

    ignoreInit = TRUE

  )


  # ----------------------------------------
  # VISIBLE SAMPLES
  # ----------------------------------------

  visibleSamples <- reactive({

    x <- samples()

    k <- min(shown(), length(x))

    if (k == 0) {
      return(numeric(0))
    }

    x[seq_len(k)]

  })


  # ----------------------------------------
  # WECO CHECK
  # ----------------------------------------

  checkWECO <- reactive({

    x <- visibleSamples()

    p <- parameters()

    if (length(x) == 0) {

      return(list(
        flagged = logical(0),
        rules = integer(0)
      ))

    }

    z <- (x - p$mu) / p$se

    checkRules(z)

  })


  # ----------------------------------------
  # WECO STATUS
  # ----------------------------------------

  output$wecoStatus <- renderUI({

    if (!input$weco) {
      return(NULL)
    }

    x <- visibleSamples()

    if (length(x) == 0) {

      return(
        div(
          class = "status-box waiting",
          "No samples plotted yet."
        )
      )

    }

    result <- checkWECO()

    if (length(result$rules) > 0) {

      descriptions <- c(
        "Rule 1: Point beyond 3 sigma",
        "Rule 2: 2 of 3 beyond 2 sigma",
        "Rule 3: 4 of 5 beyond 1 sigma",
        "Rule 4: 8 consecutive points on one side"
      )

      div(
        class = "status-box out-control",

        "Process is out of statistical control",

        tags$br(),

        tags$small(
          paste(
            descriptions[result$rules],
            collapse = "; "
          )
        )
      )

    } else {

      div(
        class = "status-box in-control",
        "Process is in statistical control"
      )

    }

  })


  # ========================================
  # DRAW CHART
  # ========================================

  output$samplePlot <- renderPlot({

    p <- parameters()

    x <- visibleSamples()

    mu <- p$mu
    se <- p$se

    N <- p$numSamples

    yMin <- mu - 3.5 * se
    yMax <- mu + 3.5 * se

    par(
      mar = c(5, 5, 4, 13),
      bg = "white",
      xpd = FALSE
    )

    plot(
      NA,

      xlim = c(0.5, N + 0.5),

      ylim = c(yMin, yMax),

      xlab = "Sample Number",

      ylab = "Sample Means",

      main = expression(
        bar(X) ~ "Control Chart"
      ),

      xaxt = "n",
      yaxt = "n",

      bty = "n"
    )


    # --------------------------------------
    # AXES
    # --------------------------------------

    if (N <= 40) {

      ticks <- seq_len(N)

    } else {

      ticks <- pretty(c(1, N))

      ticks <- ticks[
        ticks >= 1 & ticks <= N
      ]

    }

    axis(
      1,
      at = ticks,
      labels = ticks,
      cex.axis = 0.8
    )

    axis(2, las = 1)


    # --------------------------------------
    # GRID
    # --------------------------------------

    abline(
      h = pretty(c(yMin, yMax)),
      col = "grey92"
    )


    # --------------------------------------
    # CONTROL LINE FUNCTION
    # --------------------------------------

    addControlLine <- function(
    y,
    colour,
    label,
    lty = 1
    ) {

      abline(
        h = y,
        col = colour,
        lwd = 2,
        lty = lty
      )

      par(xpd = NA)

      usr <- par("usr")

      labelX <- usr[2] +
        0.08 * (usr[2] - usr[1])

      if (input$showValues) {

        labelText <- paste0(
          label,
          " = ",
          sprintf("%.2f", y)
        )

      } else {

        labelText <- label

      }

      text(
        x = labelX,
        y = y,
        labels = labelText,
        adj = 0,
        col = colour,
        cex = 0.9
      )

      par(xpd = FALSE)

    }


    # --------------------------------------
    # CENTRE LINE
    # --------------------------------------

    if (input$showMean) {

      addControlLine(
        mu,
        "darkgreen",
        "\u03bc"
      )

    }


    # --------------------------------------
    # THREE SIGMA
    # --------------------------------------

    if (input$show3) {

      addControlLine(
        mu + 3 * se,
        "red",
        "+3\u03c3"
      )

      addControlLine(
        mu - 3 * se,
        "red",
        "-3\u03c3"
      )

    }


    # --------------------------------------
    # TWO SIGMA
    # --------------------------------------

    if (input$show2) {

      addControlLine(
        mu + 2 * se,
        "darkorange",
        "+2\u03c3",
        2
      )

      addControlLine(
        mu - 2 * se,
        "darkorange",
        "-2\u03c3",
        2
      )

    }


    # --------------------------------------
    # ONE SIGMA
    # --------------------------------------

    if (input$show1) {

      addControlLine(
        mu + se,
        "steelblue",
        "+1\u03c3",
        3
      )

      addControlLine(
        mu - se,
        "steelblue",
        "-1\u03c3",
        3
      )

    }


    # --------------------------------------
    # SAMPLE MEANS
    # --------------------------------------

    k <- length(x)

    if (k > 0) {

      sampleNumbers <- seq_len(k)

      if (k > 1) {

        lines(
          sampleNumbers,
          x,
          col = "black",
          lwd = 1.2
        )

      }

      points(
        sampleNumbers,
        x,
        pch = 19,
        cex = 1.1,
        col = "black"
      )


      # ------------------------------------
      # WECO HIGHLIGHTING
      # ------------------------------------

      if (input$weco) {

        result <- checkWECO()

        flagged <- which(result$flagged)

        if (length(flagged) > 0) {

          points(
            flagged,
            x[flagged],
            pch = 21,
            bg = "red",
            col = "darkred",
            cex = 1.4,
            lwd = 1.5
          )

        }

      }

    }

  })

}


# ==========================================
# RUN APP
# ==========================================

shinyApp(ui = ui, server = server)
