module WrapSummaryHelper
  def wrap_summary(condition, summary, &)
    if condition
      tag.details { tag.summary { summary } + capture(&) }
    else
      capture(&)
    end
  end
end
