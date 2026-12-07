# frozen_string_literal: true

day = -> (date) { date.day == 1 ? "1er" : "%-d" }
long_date = -> (date, _) { "#{day[date]} %B %Y" }
long_date_with_time = -> (time, _) { "#{day[time]} %B %Y à %H:%M" }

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
        default: long_date_with_time,
        long: long_date_with_time,
        long_with_time: long_date_with_time,
        long_with_time_and_day: -> (time, _) { "%A #{day[time]} %B %Y à %H:%M" },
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
