# frozen_string_literal: true

require "lutaml/model"
require "relaton"
# The document sub-tree loads on its own: a process that requires
# metanorma/document only must still have Metanorma::Utils when the site
# render helpers, heading extractor, document builder and site builders
# escape or unescape HTML and decode URL components
# (metanorma/metanorma#2062).
require_relative "utils"

# See: https://metanorma.org
module Metanorma
  # Metanorma::Document is a class-based document model for Metanorma.
  # It deals with creating a class-based document to be used for handling
  # and converting Metanorma XML documents.
  #
  # It uses Lutaml::Model::Serializable as the base for all document elements,
  # providing XML serialization/deserialization via a declarative DSL.
  #
  # It is intended to replace the current (previous?) system of Metanorma
  # programs communicating with one another with XML files, but also allow
  # for a seamless migration from/to those.
  module Document
    autoload :BibliographySort, "metanorma/document/bibliography_sort"
    autoload :Bilingual, "metanorma/document/bilingual"
    autoload :Builder, "metanorma/document/builder"
    autoload :StemMathCache, "metanorma/document/stem_math_cache"
    autoload :HtmlMathHydrationCache,
             "metanorma/document/html_math_hydration_cache"
    autoload :ClauseTypes, "metanorma/document/clause_types"
    autoload :Collection, "metanorma/document/collection"
    autoload :Components, "metanorma/document/components"
    # Stage 2 of the committee reference (relaton/relaton#680, part 6):
    # presentation XML → the one committee shape, resolved through the unit
    # register.
    autoload :Committee, "metanorma/document/committee"
    # Mirror: the format lives in the metanorma-mirror gem; this gem
    # registers its model knowledge (handlers, mark tables, id
    # categories) through the gem's seams.
    autoload :MirrorSeed, "metanorma/document/mirror_seed"
    autoload :DataTypes, "metanorma/document/data_types"
    autoload :Elements, "metanorma/document/elements"
    autoload :GrammarVocabulary, "metanorma/document/grammar_vocabulary"
    autoload :JsonSchema, "metanorma/document/json_schema"
    autoload :ModelAccess, "metanorma/document/model_access"
    autoload :NativeModels, "metanorma/document/native_models"
    autoload :OrderedChildren, "metanorma/document/ordered_children"
    autoload :WalkableAttributes, "metanorma/document/walkable_attributes"
    autoload :XMLDocument, "metanorma/document/xml_document"
    autoload :PlainText, "metanorma/document/plain_text"
    autoload :PlanSupport, "metanorma/document/plan_support"
    autoload :FormattedReference, "metanorma/document/formatted_reference"
    autoload :ReferenceAnchor, "metanorma/document/reference_item"
    autoload :ReferenceItem, "metanorma/document/reference_item"
    autoload :Reference, "metanorma/document/reference"
    autoload :ReferenceItemData, "metanorma/document/reference_item"
    autoload :Relaton, "metanorma/document/relaton"
    autoload :RenderingContract, "metanorma/document/rendering_contract"
    autoload :Root, "metanorma/document/root"
    autoload :Site, "metanorma/document/site"
    autoload :SitePipeline, "metanorma/document/collection/pipeline"
    autoload :SiteBundle, "metanorma/document/site_bundle"
    autoload :SiteModel, "metanorma/document/site_model"
    # Shared NISO STS transformer engine (metanorma-document#165):
    # trunk + publisher profiles; the ISO/OIML flavors register
    # profiles and delegate here.
    autoload :Sts, "metanorma/document/sts"
    autoload :UpdateUnits, "metanorma/document/update_units"
    autoload :Version, "metanorma/document/version"
    autoload :VERSION, "metanorma/document/version"
    autoload :CLI, "metanorma/document/cli"

    module_function

    def from_file(file)
      # For now, we cannot parse arbitrary XML into Lutaml models without knowing
      # the target class. This will be addressed in a future refactoring.
      # BasicDocument does not have XML root mapping and cannot be used to parse
      # documents directly. Use a flavor document model for specific flavors.
      raise NotImplementedError,
            "BasicDocument cannot parse XML directly. " \
            "Use a flavor document model (e.g. Metanorma::Standoc::Document::Root " \
            "from metanorma-standoc), or implement a custom parser."
    end
  end

  autoload :BasicDocument, "#{__dir__}/basic_document"
  autoload :DocumentCollection, "metanorma/document_collection"
  autoload :Html, "metanorma/html"
  autoload :Docx, "metanorma/docx"
end

require_relative "mirror"
