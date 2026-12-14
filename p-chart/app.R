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

generateExamSamples <- function(N, p, n, se) {

  # Generate ordinary binomial sample proportions

  proportions <- rbinom(
    N,
    size = n,
    prob = p
  ) / n

  # Randomly choose the process change

  scenario <- sample(
    c("proportionShift", "variabilityIncrease"),
    size = 1
  )

  # For very small n, the requested 1.8-fold
  # increase in standard deviation is not
  # possible with a fixed-size binomial sample.

  if (scenario == "variabilityIncrease" && n < 4) {
    scenario <- "proportionShift"
  }


  # ----------------------------------------
  # SCENARIO 1: SHIFT IN PROPORTION
  # ----------------------------------------

  if (scenario == "proportionShift" && N >= 3) {

    direction <- sample(c(-1, 1), 1)

    newP <- p + direction * se

    # Keep the probability between 0 and 1

    newP <- max(0, min(1, newP))

    proportions[3:N] <- rbinom(
      N - 2,
      size = n,
      prob = newP
    ) / n

  }


  # ----------------------------------------
  # SCENARIO 2: INCREASED VARIABILITY
  # ----------------------------------------

  if (scenario == "variabilityIncrease" && N >= 6) {

    # Beta-binomial model:
    # Var(p-hat) = p(1-p)/n *
    #              [1 + (n-1)rho]
    #
    # Target standard deviation = 1.8 * se

    varianceFactor <- 1.8^2

    rho <- (varianceFactor - 1) / (n - 1)

    concentration <- (1 / rho) - 1

    alpha <- p * concentration
    beta <- (1 - p) * concentration

    # Each sample has a randomly varying
    # underlying probability.

    varyingP <- rbeta(
      N - 5,
      shape1 = alpha,
      shape2 = beta
    )

    proportions[6:N] <- rbinom(
      N - 5,
      size = n,
      prob = varyingP
    ) / n

  }

  proportions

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

  titlePanel("p-Chart"),

  sidebarLayout(

    sidebarPanel(

      h4("Population Parameters"),

      numericInput(
        "p",
        "Population Proportion:",
        value = 0.20,
        min = 0.001,
        max = 0.999,
        step = 0.01
      ),

      numericInput(
        "n",
        "Sample Size:",
        value = 100,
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

      selectInput(
        "digits",
        "Decimal Places:",
        choices = c(
          "2 decimal places" = 2,
          "3 decimal places" = 3
        ),
        selected = 3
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

  # Store parameters for the current run

  runParameters <- reactiveVal(NULL)


  # ----------------------------------------
  # PARAMETERS
  # ----------------------------------------

  parameters <- reactive({

    req(
      input$p,
      input$n,
      input$numSamples
    )

    validate(

      need(
        is.finite(input$p) &&
          input$p > 0 &&
          input$p < 1,
        "Population proportion must be between 0 and 1."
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
      p = input$p,
      n = input$n,
      numSamples = input$numSamples,

      se = sqrt(
        input$p * (1 - input$p) / input$n
      )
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


  # ----------------------------------------
  # RESET PAUSE BUTTON
  # ----------------------------------------

  resetPause <- function() {

    paused(FALSE)

    updateActionButton(
      session,
      "pause",
      label = "Pause"
    )

  }


  # ----------------------------------------
  # ANIMATION TIMING
  # ----------------------------------------

  sampleDelay <- function(k, total) {

    if (k == 0) {
      return(1)
    }

    if (total <= 1) {
      return(0)
    }

    # Remaining four seconds distributed
    # across the remaining samples.

    rates <- exp(
      -2.5 * (0:(total - 2)) /
        max(1, total - 1)
    )

    4 * rates[k] / sum(rates)

  }


  # ========================================
  # ANIMATION FUNCTION
  # ========================================

  animateSample <- function(token, k, total, delay) {

    later::later(function() {

      # Ignore callbacks from old animations

      if (isolate(animationToken()) != token) {
        return()
      }

      if (!isTRUE(isolate(running()))) {
        return()
      }

      if (isTRUE(isolate(paused()))) {
        return()
      }


      # Plot the next proportion

      shown(k)


      # ====================================
      # AUTOMATIC WECO STOP
      # ====================================

      if (isTRUE(isolate(input$stopOutOfControl))) {

        p0 <- isolate(runParameters())

        x <- isolate(samples())[seq_len(k)]

        z <- (x - p0$p) / p0$se

        result <- checkRules(z)

        if (length(result$rules) > 0) {

          running(FALSE)

          return()

        }

      }


      # ------------------------------------
      # END OF SAMPLING
      # ------------------------------------

      if (k >= total) {

        running(FALSE)

        return()

      }


      # ------------------------------------
      # NEXT SAMPLE
      # ------------------------------------

      nextDelay <- sampleDelay(k, total)

      animateSample(
        token,
        k + 1,
        total,
        nextDelay
      )

    }, delay)

  }


  # ========================================
  # PAUSE / RESUME
  # ========================================

  observeEvent(input$pause, {

    if (!isTRUE(isolate(running()))) {
      return()
    }

    if (!isTRUE(isolate(paused()))) {

      # PAUSE

      paused(TRUE)

      # Cancel the currently scheduled callback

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

        animateSample(
          token,
          k + 1,
          total,
          sampleDelay(k, total)
        )

      }

      updateActionButton(
        session,
        "pause",
        label = "Pause"
      )

    }

  })


  # ========================================
  # GENERATE SAMPLES
  # ========================================

  observeEvent(input$generate, {

    p0 <- parameters()

    stopAnimation()
    resetPause()

    if (isTRUE(input$examMode)) {

      newSamples <- generateExamSamples(
        N = p0$numSamples,
        p = p0$p,
        n = p0$n,
        se = p0$se
      )

    } else {

      # Each sample is binomial with
      # the same fixed sample size.

      newSamples <- rbinom(
        p0$numSamples,
        size = p0$n,
        prob = p0$p
      ) / p0$n

    }

    runParameters(p0)

    samples(newSamples)

    shown(0)

    running(TRUE)

    token <- isolate(animationToken())

    # First proportion after one second

    animateSample(
      token = token,
      k = 1,
      total = length(newSamples),
      delay = 1
    )

  })


  # ========================================
  # RESET CHART
  # ========================================

  observeEvent(input$reset, {

    stopAnimation()
    resetPause()

    samples(numeric(0))
    shown(0)

    runParameters(NULL)

  })


  # ========================================
  # RESET WHEN PARAMETERS CHANGE
  # ========================================

  observeEvent(

    list(
      input$p,
      input$n,
      input$numSamples
    ),

    {

      stopAnimation()
      resetPause()

      samples(numeric(0))
      shown(0)

      runParameters(NULL)

    },

    ignoreInit = TRUE

  )


  # ========================================
  # VISIBLE SAMPLE PROPORTIONS
  # ========================================

  visibleSamples <- reactive({

    x <- samples()

    k <- min(shown(), length(x))

    if (k == 0) {
      return(numeric(0))
    }

    x[seq_len(k)]

  })


  # ========================================
  # WECO CHECK
  # ========================================

  checkWECO <- reactive({

    x <- visibleSamples()

    p0 <- runParameters()

    if (length(x) == 0 || is.null(p0)) {

      return(list(
        flagged = logical(0),
        rules = integer(0)
      ))

    }

    z <- (x - p0$p) / p0$se

    checkRules(z)

  })


  # ========================================
  # WECO STATUS
  # ========================================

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
  # DRAW P-CHART
  # ========================================

  output$samplePlot <- renderPlot({

    p0 <- parameters()

    x <- visibleSamples()

    p <- p0$p
    se <- p0$se

    N <- p0$numSamples

    digits <- as.integer(input$digits)


    # --------------------------------------
    # CONTROL LIMITS
    # --------------------------------------

    upper3 <- min(1, p + 3 * se)
    lower3 <- max(0, p - 3 * se)

    upper2 <- min(1, p + 2 * se)
    lower2 <- max(0, p - 2 * se)

    upper1 <- min(1, p + se)
    lower1 <- max(0, p - se)


    # --------------------------------------
    # VERTICAL AXIS RANGE
    # --------------------------------------

    # Include control limits and all
    # currently displayed proportions.

    yValues <- c(
      lower3,
      upper3,
      p,
      x
    )

    padding <- max(0.01, 0.5 * se)

    yMin <- max(
      0,
      min(yValues) - padding
    )

    yMax <- min(
      1,
      max(yValues) + padding
    )

    # Prevent a zero-height plotting range

    if (yMax <= yMin) {
      yMin <- max(0, p - 0.05)
      yMax <- min(1, p + 0.05)
    }


    # --------------------------------------
    # PLOT SETTINGS
    # --------------------------------------

    par(
      mar = c(5, 5, 4, 13),
      bg = "white",
      xpd = FALSE
    )


    # --------------------------------------
    # EMPTY CHART
    # --------------------------------------

    plot(
      NA,

      xlim = c(0.5, N + 0.5),

      ylim = c(yMin, yMax),

      xlab = "Sample Number",

      ylab = "Sample Proportions",

      main = "p-Chart",

      xaxt = "n",
      yaxt = "n",

      bty = "n",

      yaxs = "i"
    )


    # --------------------------------------
    # HORIZONTAL AXIS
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


    # --------------------------------------
    # VERTICAL AXIS
    # --------------------------------------

    yTicks <- pretty(c(yMin, yMax))

    yTicks <- yTicks[
      yTicks >= yMin &
        yTicks <= yMax
    ]

    axis(
      2,
      at = yTicks,
      labels = sprintf(
        paste0("%.", digits, "f"),
        yTicks
      ),
      las = 1
    )


    # --------------------------------------
    # LIGHT GRID
    # --------------------------------------

    abline(
      h = yTicks,
      col = "grey92"
    )


    # ======================================
    # CONTROL LINE FUNCTION
    # ======================================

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
          sprintf(
            paste0("%.", digits, "f"),
            y
          )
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
        p,
        "darkgreen",
        "p"
      )

    }


    # --------------------------------------
    # THREE SIGMA
    # --------------------------------------

    if (input$show3) {

      addControlLine(
        upper3,
        "red",
        "+3\u03c3"
      )

      addControlLine(
        lower3,
        "red",
        "-3\u03c3"
      )

    }


    # --------------------------------------
    # TWO SIGMA
    # --------------------------------------

    if (input$show2) {

      addControlLine(
        upper2,
        "darkorange",
        "+2\u03c3",
        2
      )

      addControlLine(
        lower2,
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
        upper1,
        "steelblue",
        "+1\u03c3",
        3
      )

      addControlLine(
        lower1,
        "steelblue",
        "-1\u03c3",
        3
      )

    }


    # ======================================
    # PLOT SAMPLE PROPORTIONS
    # ======================================

    k <- length(x)

    if (k > 0) {

      sampleNumbers <- seq_len(k)

      # Join consecutive proportions

      if (k > 1) {

        lines(
          sampleNumbers,
          x,
          col = "black",
          lwd = 1.2
        )

      }

      # Plot circular markers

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

        flagged <- which(
          result$flagged
        )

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

shinyApp(
  ui = ui,
  server = server
)
