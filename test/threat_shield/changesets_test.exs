defmodule ThreatShield.ChangesetsTest do
  @moduledoc """
  Validation rules of the schemas: lengths that match the database columns, number
  ranges, and attribute values.
  """
  use ThreatShield.DataCase, async: true

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.Assets.Asset
  alias ThreatShield.Mitigations.Mitigation
  alias ThreatShield.Risks.Risk
  alias ThreatShield.Components.Component
  alias ThreatShield.Threats.Threat

  @long_text String.duplicate("x", 4001)
  @long_line String.duplicate("x", 256)

  test "descriptions are limited to the column size" do
    for {schema, extra} <- [
          {Asset, %{}},
          {Risk, %{}},
          {Mitigation, %{}},
          {Threat, %{}},
          {Component, %{}}
        ] do
      changeset = schema.changeset(struct(schema), Map.put(extra, :description, @long_text))

      assert %{description: ["should be at most 4000 character(s)"]} = errors_on(changeset),
             "#{inspect(schema)}"
    end
  end

  test "names are limited" do
    assert %{name: ["should be at most 60 character(s)"]} =
             errors_on(Threat.changeset(%Threat{}, %{name: String.duplicate("x", 61)}))

    assert %{
             name: ["should be at most 255 character(s)"],
             location: ["should be at most 255 character(s)"]
           } =
             errors_on(
               Organisation.changeset(%Organisation{}, %{name: @long_line, location: @long_line})
             )
  end

  test "mitigation text fields are limited to the column size" do
    changeset =
      Mitigation.changeset(%Mitigation{}, %{
        implementation_notes: @long_line,
        verification_method: @long_line,
        verification_result: @long_line,
        issue_link: @long_line
      })

    errors = errors_on(changeset)

    for field <- [:implementation_notes, :verification_method, :verification_result, :issue_link] do
      assert errors[field] == ["should be at most 255 character(s)"]
    end
  end

  test "risk numbers have ranges" do
    changeset =
      Risk.changeset(%Risk{}, %{
        likelihood: 6,
        impact: 0,
        target_likelihood: "x",
        treatment: "ignore",
        status: "mitigated",
        events_per_year: -1,
        cost_per_event: 3_000_000_000
      })

    errors = errors_on(changeset)

    for field <- [:likelihood, :impact, :target_likelihood, :treatment, :status] do
      assert errors[field] == ["is invalid"]
    end

    assert errors.events_per_year == ["must be greater than or equal to 0"]
    assert errors.cost_per_event == ["must be less than or equal to 2147483647"]

    valid =
      Risk.changeset(%Risk{}, %{likelihood: 5, impact: 1, events_per_year: 0, cost_per_event: 1})

    assert Map.keys(errors_on(valid)) -- [:name, :description] == []
  end

  test "asset protection levels are from 1 to 5, and the classification is a known level" do
    changeset =
      Asset.changeset(%Asset{}, %{
        confidentiality: 6,
        integrity: 0,
        availability: 5,
        classification: "secret",
        owner_text: String.duplicate("x", 101)
      })

    errors = errors_on(changeset)
    assert errors.confidentiality == ["is invalid"]
    assert errors.integrity == ["is invalid"]
    refute Map.has_key?(errors, :availability)
    assert errors.classification == ["is invalid"]
    assert errors.owner_text == ["should be at most 100 character(s)"]
  end

  test "attribute values must be short texts" do
    for {schema, name} <- [{Organisation, "Industry"}, {Component, "Database"}] do
      assert %{attributes: [message]} =
               errors_on(schema.changeset(struct(schema), %{attributes: %{name => %{"x" => 1}}}))

      assert message =~ "texts of at most 500 characters"

      assert %{attributes: [_]} =
               errors_on(
                 schema.changeset(struct(schema), %{
                   attributes: %{name => String.duplicate("x", 501)}
                 })
               )

      valid = schema.changeset(struct(schema), %{attributes: %{name => "some value"}})
      refute Map.has_key?(errors_on(valid), :attributes)
    end
  end

  test "a component accepts only the defined attribute names" do
    changeset = Component.changeset(%Component{}, %{attributes: %{"Industry" => "Finance"}})
    assert errors_on(changeset).attributes == ["may only have the defined names"]
  end
end
