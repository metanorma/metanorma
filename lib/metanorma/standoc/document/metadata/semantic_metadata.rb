# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Metadata
      # <semantic-metadata> carries semantic flags about the document:
      # stage-published, and the document-attribute metadata the flavor
      # declares (`semantic-metadata-<name>: value`, emitted as
      # <name>value</name>): the ISO 10303 project leader/editor
      # records, the BSI supplement flags and UPI, the IHO annex marker.
      class SemanticMetadata < Lutaml::Model::Serializable
        attribute :stage_published, :string
        attribute :project_leader_firstname, :string
        attribute :project_leader_lastname, :string
        attribute :project_leader_address_affiliation, :string
        attribute :project_leader_address_street, :string
        attribute :project_leader_address_city, :string
        attribute :project_leader_address_state, :string
        attribute :project_leader_address_postcode, :string
        attribute :project_leader_address_country, :string
        attribute :project_leader_phone, :string
        attribute :project_leader_fax, :string
        attribute :project_leader_email, :string
        attribute :project_editor_firstname, :string
        attribute :project_editor_lastname, :string
        attribute :project_editor_address_affiliation, :string
        attribute :project_editor_address_street, :string
        attribute :project_editor_address_city, :string
        attribute :project_editor_address_state, :string
        attribute :project_editor_address_postcode, :string
        attribute :project_editor_address_country, :string
        attribute :project_editor_phone, :string
        attribute :project_editor_fax, :string
        attribute :project_editor_email, :string
        attribute :annex_informative, :string
        attribute :suppl_type, :string
        attribute :suppl_version, :string
        attribute :upi, :string

        xml do
          element "semantic-metadata"
          map_element "stage-published", to: :stage_published
          map_element "project-leader-firstname",
                      to: :project_leader_firstname
          map_element "project-leader-lastname",
                      to: :project_leader_lastname
          map_element "project-leader-address-affiliation",
                      to: :project_leader_address_affiliation
          map_element "project-leader-address-street",
                      to: :project_leader_address_street
          map_element "project-leader-address-city",
                      to: :project_leader_address_city
          map_element "project-leader-address-state",
                      to: :project_leader_address_state
          map_element "project-leader-address-postcode",
                      to: :project_leader_address_postcode
          map_element "project-leader-address-country",
                      to: :project_leader_address_country
          map_element "project-leader-phone", to: :project_leader_phone
          map_element "project-leader-fax", to: :project_leader_fax
          map_element "project-leader-email", to: :project_leader_email
          map_element "project-editor-firstname",
                      to: :project_editor_firstname
          map_element "project-editor-lastname",
                      to: :project_editor_lastname
          map_element "project-editor-address-affiliation",
                      to: :project_editor_address_affiliation
          map_element "project-editor-address-street",
                      to: :project_editor_address_street
          map_element "project-editor-address-city",
                      to: :project_editor_address_city
          map_element "project-editor-address-state",
                      to: :project_editor_address_state
          map_element "project-editor-address-postcode",
                      to: :project_editor_address_postcode
          map_element "project-editor-address-country",
                      to: :project_editor_address_country
          map_element "project-editor-phone", to: :project_editor_phone
          map_element "project-editor-fax", to: :project_editor_fax
          map_element "project-editor-email", to: :project_editor_email
          map_element "annex-informative", to: :annex_informative
          map_element "suppl-type", to: :suppl_type
          map_element "suppl-version", to: :suppl_version
          map_element "upi", to: :upi
        end
      end
    end
  end
end
