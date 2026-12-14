defmodule ThreatShield.DynamicAttribute do
  @moduledoc """
  An additional attribute of an organisation or a system.

  The values are stored in a map. `sample_values` are shown as examples in the forms.
  """

  @enforce_keys [:name, :description, :sample_values]
  defstruct [:name, :description, :sample_values]

  @max_value_length 500

  @doc """
  Validates the attribute map of a changeset: every value must be a string of at
  most #{@max_value_length} characters.
  """
  def validate_values(%Ecto.Changeset{} = changeset, field) do
    Ecto.Changeset.validate_change(changeset, field, fn _field, attributes ->
      if is_map(attributes) and Enum.all?(attributes, &valid_value?/1) do
        []
      else
        [{field, "must be texts of at most #{@max_value_length} characters"}]
      end
    end)
  end

  defp valid_value?({_key, value}) when is_binary(value),
    do: String.length(value) <= @max_value_length

  defp valid_value?(_), do: false
end
