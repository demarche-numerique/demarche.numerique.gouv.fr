# frozen_string_literal: true

# French writes the day without a leading zero, and "1er" for the first of the month.
long_date = -> (date, _) { date.day == 1 ? "1er %B %Y" : "%-d %B %Y" }
long_date_with_time = -> (time, _) { time.day == 1 ? "1er %B %Y à %H:%M" : "%-d %B %Y à %H:%M" }

{
  :fr => {
    :time => {
      :formats => {
        veryshort: lambda { |time, _|
          if time.year == Date.current.year
            "%d/%m %H:%M"
          else
            "%d/%m/%Y %H:%M"
          end
        },
        long: long_date_with_time,
        long_with_time: long_date_with_time,
        long_with_time_and_day: -> (time, _) { time.day == 1 ? "%A 1er %B %Y à %H:%M" : "%A %-d %B %Y à %H:%M" },
      },
    },

    date: {
      formats: {
        default: long_date,
        long: long_date,
      },
    },

    datetime: {
      distance_in_words: {
        x_weeks: {
          one: "1 semaine",
          other: "%{count} semaines",
        },
      },
    },
  },
}
