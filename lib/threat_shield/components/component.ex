defmodule ThreatShield.Components.Component do
  use Ecto.Schema
  import Ecto.Changeset

  alias ThreatShield.Accounts.Organisation
  alias ThreatShield.DynamicAttribute
  alias ThreatShield.Keys

  @attributes [
    %DynamicAttribute{
      name: "Application type",
      description:
        "Examples of application types are online-shops, information systems, web applications, etc.",
      sample_values: [
        "online shop",
        "information system",
        "web application",
        "mobile app",
        "REST API",
        "desktop application"
      ]
    },
    %DynamicAttribute{
      name: "Audience",
      description: "Examples of audiences are customers, employees, partners, etc.",
      sample_values: ["customers", "employees", "partners", "suppliers", "general public"]
    },
    %DynamicAttribute{
      name: "Application Framework",
      description: "Examples of application frameworks are Django, Ruby on Rails, Flutter.",
      sample_values: ["Django", "Ruby on Rails", "Spring Boot", "Phoenix", "Flutter", "React"]
    },
    %DynamicAttribute{
      name: "Database",
      description: "Examples of databases are Postgres, MySQL, Neo4j.",
      sample_values: ["PostgreSQL", "MySQL", "Oracle", "SQL Server", "MongoDB", "Neo4j"]
    },
    %DynamicAttribute{
      name: "Security frameworks",
      description:
        "Examples of authentication frameworks are Passport.js, Okta, Keycloak, Spring Security.",
      sample_values: ["Keycloak", "Okta", "Spring Security", "Passport.js", "Microsoft Entra ID"]
    },
    %DynamicAttribute{
      name: "Infrastructure",
      description:
        "Examples of infrastructure are AWS, Azure, GCP, Kubernetes, On-Premise, Windows Server, etc.",
      sample_values: ["AWS", "Azure", "GCP", "Kubernetes", "on-premise", "Windows Server"]
    }
  ]

  schema "components" do
    field :attributes, :map, default: %{}
    field :key, :string
    field :name, :string
    field :description, :string
    belongs_to :organisation, ThreatShield.Accounts.Organisation

    has_many :threats, ThreatShield.Threats.Threat
    has_many :assets, ThreatShield.Assets.Asset

    timestamps()
  end

  @doc false
  def changeset(component, attrs) do
    component
    |> cast(attrs, [:key, :name, :description, :attributes])
    |> Keys.validate()
    |> validate_required([:name, :description])
    |> validate_length(:name, max: 60)
    |> validate_length(:description, max: 4000)
    |> DynamicAttribute.validate_values(:attributes)
    |> DynamicAttribute.validate_names(:attributes, @attributes)
    |> unique_constraint([:organisation_id, :name],
      error_key: :name,
      message: "is already used by another system of this organisation"
    )
  end

  def attributes() do
    @attributes
  end

  def describe(%__MODULE__{name: name, description: description, attributes: attributes}) do
    name_string = """
    The name of the system is "#{name}". It can be described as follows: "#{description}".
    """

    attribute_values =
      "The system has the following properties:\n" <>
        (attributes
         |> Enum.filter(fn {_, val} -> val != "" end)
         |> Enum.map_join("\n", fn {key, val} -> ~s{"#{key}: ", "#{val}"} end))

    attribute_description =
      "The system properties have the following user-facing descriptions:\n" <>
        (@attributes
         |> Enum.map_join("\n", fn d -> ~s{"#{d.name}: ", "#{d.description}"} end))

    [name_string, attribute_values, attribute_description]
    |> Enum.join(" ")
  end

  import Ecto.Query

  def from() do
    from(e in __MODULE__, as: :component)
  end

  def get(id) do
    from(e in __MODULE__, as: :component, where: e.id == ^id)
  end

  def for_user(query, user_id) do
    query
    |> join(:inner, [component: s], assoc(s, :organisation), as: :organisation)
    |> Organisation.for_user(user_id)
  end

  def for_user(query, user_id, right) do
    query
    |> join(:inner, [component: s], assoc(s, :organisation), as: :organisation)
    |> Organisation.for_user(user_id, right)
  end

  def for_organisation(query, org_id) do
    where(query, organisation_id: ^org_id)
  end

  def preload_organisation(query) do
    query
    |> preload([organisation: o], organisation: o)
  end

  def with_org_components(query) do
    query
    |> join(:left, [organisation: o], assoc(o, :components), as: :org_components)
    |> preload([organisation: o, org_components: s], organisation: {o, :components})
  end

  def preload_membership(query) do
    query
    |> preload([organisation: o, memberships: m], organisation: {o, :memberships})
  end

  def with_assets(query) do
    query
    |> join(:left, [component: s], assoc(s, :assets), as: :assets)
    |> preload([assets: a], assets: a)
  end

  def with_threats(query) do
    query
    |> join(:left, [component: s], assoc(s, :threats), as: :threats)
    |> preload([threats: t], threats: t)
  end

  def select(query) do
    select(query, [component: s], s)
  end
end
