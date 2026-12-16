defmodule ThreatShield.Risks.RiskScale do
  @moduledoc """
  The scale on which an organisation rates its risks: five levels of likelihood and of
  impact, each with a name and a description, and the limits of the risk levels.

  The score of a rating is likelihood × impact, from 1 to 25. A score below `medium_from` is
  low, a score below `high_from` is medium, and the rest is high. The scale changes only the
  names and the limits; the ratings of the risks stay as they are.

  `accept_up_to` is the highest risk level that may be accepted, see
  `ThreatShield.Risks.accept_risk/3`.

  An organisation without its own scale uses `default/0`.
  """
  use Ecto.Schema
  use Gettext, backend: ThreatShieldWeb.Gettext
  import Ecto.Changeset

  @levels 1..5
  @max_score 25
  @risk_levels [:low, :medium, :high]

  defmodule Level do
    @moduledoc "One level of likelihood or impact."
    use Ecto.Schema
    import Ecto.Changeset

    @primary_key false
    embedded_schema do
      field :name, :string
      field :description, :string
    end

    def changeset(level, attrs) do
      level
      |> cast(attrs, [:name, :description])
      |> validate_required([:name])
      |> validate_length(:name, max: 40)
      |> validate_length(:description, max: 500)
    end
  end

  @primary_key false
  embedded_schema do
    embeds_many :likelihood, Level, on_replace: :delete
    embeds_many :impact, Level, on_replace: :delete
    field :medium_from, :integer
    field :high_from, :integer
    field :accept_up_to, Ecto.Enum, values: @risk_levels, default: :medium
  end

  def changeset(scale, attrs) do
    scale
    |> cast(attrs, [:medium_from, :high_from, :accept_up_to])
    |> cast_embed(:likelihood, required: true)
    |> cast_embed(:impact, required: true)
    |> validate_required([:medium_from, :high_from, :accept_up_to])
    |> validate_number(:medium_from, greater_than: 1)
    |> validate_number(:high_from, less_than_or_equal_to: @max_score)
    |> validate_limits()
    |> validate_length(:likelihood, is: 5)
    |> validate_length(:impact, is: 5)
  end

  defp validate_limits(changeset) do
    medium = get_field(changeset, :medium_from)
    high = get_field(changeset, :high_from)

    if is_integer(medium) and is_integer(high) and high <= medium,
      do: add_error(changeset, :high_from, "must be greater than the limit for medium"),
      else: changeset
  end

  def levels(), do: @levels

  @doc """
  The scale of the organisation, or the default scale.
  """
  def of(%{risk_scale: %__MODULE__{} = scale}), do: scale
  def of(_organisation), do: default()

  def default() do
    level = fn name, description -> %Level{name: name, description: description} end

    %__MODULE__{
      likelihood: [
        level.(dgettext("risks", "Rare"), dgettext("risks", "Less than once in ten years")),
        level.(dgettext("risks", "Unlikely"), dgettext("risks", "Once in three to ten years")),
        level.(dgettext("risks", "Possible"), dgettext("risks", "Once in one to three years")),
        level.(dgettext("risks", "Likely"), dgettext("risks", "Once or more a year")),
        level.(dgettext("risks", "Almost certain"), dgettext("risks", "Once or more a month"))
      ],
      impact: [
        level.(dgettext("risks", "Negligible"), dgettext("risks", "No noticeable damage")),
        level.(dgettext("risks", "Minor"), dgettext("risks", "Small damage, fixed in a day")),
        level.(
          dgettext("risks", "Moderate"),
          dgettext("risks", "Noticeable damage or a short outage of important services")
        ),
        level.(
          dgettext("risks", "Major"),
          dgettext("risks", "High costs, a long outage, or a reportable data breach")
        ),
        level.(
          dgettext("risks", "Severe"),
          dgettext("risks", "Threatens the existence of the organisation")
        )
      ],
      medium_from: 5,
      high_from: 10,
      accept_up_to: :medium
    }
  end

  @doc """
  The level of likelihood or impact with the given number, or `nil`.
  """
  def level(%__MODULE__{} = scale, axis, number)
      when axis in [:likelihood, :impact] and number in @levels,
      do: Enum.at(Map.fetch!(scale, axis), number - 1)

  def level(_scale, _axis, _number), do: nil

  @doc """
  The score of a rating, or `nil` if a value is missing.
  """
  def score(likelihood, impact) when likelihood in @levels and impact in @levels,
    do: likelihood * impact

  def score(_likelihood, _impact), do: nil

  @doc """
  The risk level of a score: `:low`, `:medium`, `:high`, or `nil` without a score.
  """
  def risk_level(_scale, nil), do: nil

  def risk_level(%__MODULE__{} = scale, score) when is_integer(score) do
    cond do
      score >= scale.high_from -> :high
      score >= scale.medium_from -> :medium
      true -> :low
    end
  end

  def risk_levels(), do: @risk_levels

  @doc """
  Whether a risk of the level may be accepted on the scale. A risk without a level may not.
  """
  def acceptable?(%__MODULE__{accept_up_to: limit}, level) when level in @risk_levels do
    index = &Enum.find_index(@risk_levels, fn l -> l == &1 end)
    index.(level) <= index.(limit || :medium)
  end

  def acceptable?(_scale, _level), do: false

  def risk_level_label(:low), do: dgettext("risks", "low")
  def risk_level_label(:medium), do: dgettext("risks", "medium")
  def risk_level_label(:high), do: dgettext("risks", "high")
  def risk_level_label(_none), do: dgettext("risks", "not rated")

  @doc """
  The scale as parameters for a form or an API response.
  """
  def to_map(%__MODULE__{} = scale) do
    level = fn %Level{} = l -> %{name: l.name, description: l.description} end

    %{
      likelihood: Enum.map(scale.likelihood, level),
      impact: Enum.map(scale.impact, level),
      medium_from: scale.medium_from,
      high_from: scale.high_from,
      accept_up_to: scale.accept_up_to
    }
  end
end
