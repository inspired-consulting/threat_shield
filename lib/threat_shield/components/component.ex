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

  @stereotypes [
    software: [:subsystem, :service, :module, :library],
    hardware: [:server, :client_device, :network_device, :storage],
    appliance: []
  ]

  @kinds Keyword.keys(@stereotypes)

  schema "components" do
    field :attributes, :map, default: %{}
    field :kind, Ecto.Enum, values: @kinds, default: :software
    field :stereotype, Ecto.Enum, values: @stereotypes |> Keyword.values() |> List.flatten()
    field :key, :string
    field :name, :string
    field :description, :string
    belongs_to :organisation, ThreatShield.Accounts.Organisation
    # Set only by `ThreatShield.Components`, which checks the organisation and loops.
    belongs_to :parent, __MODULE__

    has_many :children, __MODULE__, foreign_key: :parent_id

    many_to_many :threats, ThreatShield.Threats.Threat, join_through: "threat_components"
    many_to_many :assets, ThreatShield.Assets.Asset, join_through: "asset_components"

    timestamps()
  end

  @doc false
  def changeset(component, attrs) do
    component
    |> cast(attrs, [:key, :name, :description, :attributes, :kind, :stereotype])
    |> Keys.validate()
    |> validate_required([:name, :description, :kind])
    |> validate_stereotype()
    |> validate_software_attributes()
    |> validate_length(:name, max: 60)
    |> validate_length(:description, max: 4000)
    |> DynamicAttribute.validate_values(:attributes)
    |> DynamicAttribute.validate_names(:attributes, @attributes)
    |> unique_constraint([:organisation_id, :parent_id, :name],
      error_key: :name,
      message: "is already used at this place of the tree"
    )
  end

  defp validate_stereotype(changeset) do
    kind = get_field(changeset, :kind)
    allowed = Keyword.get(@stereotypes, kind, [])

    # Also a stereotype that fitted the old kind
    if get_field(changeset, :stereotype) in [nil | allowed],
      do: changeset,
      else: add_error(changeset, :stereotype, "does not fit the kind #{kind}")
  end

  # The attributes describe software. Other kinds have none.
  defp validate_software_attributes(changeset) do
    if get_field(changeset, :kind) == :software do
      changeset
    else
      given = get_change(changeset, :attributes) || %{}

      if Enum.all?(given, fn {_name, value} -> value in [nil, ""] end),
        do: put_change(changeset, :attributes, %{}),
        else: add_error(changeset, :attributes, "are only for software")
    end
  end

  def kinds(), do: @kinds

  def stereotypes(kind), do: Keyword.get(@stereotypes, kind, [])

  @doc """
  The components above the given one, the system first. `components` are all components of
  the organisation.
  """
  def path(%__MODULE__{parent_id: parent_id}, components) do
    by_id = Map.new(components, &{&1.id, &1})
    # The limit protects against a loop in the data.
    path(parent_id, by_id, [], map_size(by_id))
  end

  defp path(nil, _by_id, path, _limit), do: path
  defp path(_id, _by_id, path, 0), do: path

  defp path(id, by_id, path, limit) do
    case by_id[id] do
      nil -> path
      parent -> path(parent.parent_id, by_id, [parent | path], limit - 1)
    end
  end

  @doc """
  The name of the component with the names of the components above it, such as
  `Web shop / Payment service`.
  """
  def path_name(%__MODULE__{} = component, components),
    do: Enum.map_join(path(component, components) ++ [component], " / ", & &1.name)

  @doc """
  The parts of a component, or the systems if `parent_id` is `nil`, and all parts below them,
  in the order of the tree. Each one comes with its depth, starting at 0.
  """
  def tree(components, parent_id) do
    children = Enum.group_by(components, & &1.parent_id)
    tree(children, parent_id, 0, MapSet.new())
  end

  defp tree(children, parent_id, depth, seen) do
    children
    |> Map.get(parent_id, [])
    |> Enum.sort_by(&String.downcase(&1.name))
    |> Enum.reject(&MapSet.member?(seen, &1.id))
    |> Enum.flat_map(fn child ->
      [{child, depth} | tree(children, child.id, depth + 1, MapSet.put(seen, child.id))]
    end)
  end

  @doc """
  A short text with the kind and the stereotype, such as "software, service".
  """
  def kind_label(%__MODULE__{kind: kind, stereotype: nil}), do: label(kind)
  def kind_label(%__MODULE__{kind: kind, stereotype: s}), do: "#{label(kind)}, #{label(s)}"

  def label(value) when is_atom(value), do: value |> to_string() |> String.replace("_", " ")

  def attributes() do
    @attributes
  end

  @doc """
  Describes the component for the AI. `components` are all components of the organisation,
  for the path.
  """
  def describe(%__MODULE__{} = component, components \\ []) do
    %__MODULE__{name: name, description: description, attributes: attributes} = component

    place =
      case path(component, components) do
        [] -> "It is a system."
        path -> ~s(It is part of "#{Enum.map_join(path, " / ", & &1.name)}".)
      end

    name_string = """
    The name of the component is "#{name}". It is a #{kind_label(component)} component. \
    #{place} It can be described as follows: "#{description}".
    """

    attribute_values =
      "The component has the following properties:\n" <>
        (attributes
         |> Enum.filter(fn {_, val} -> val != "" end)
         |> Enum.map_join("\n", fn {key, val} -> ~s{"#{key}: ", "#{val}"} end))

    attribute_description =
      "The component properties have the following user-facing descriptions:\n" <>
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
