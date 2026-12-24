# frozen_string_literal: true

module Metanorma
  class Collection
    class Renderer
      # The member's :outputs is filled in a local hash and published once,
      # complete. Other members render on the pool (#705) and resolve their
      # citations to this member through FileLookup#url meanwhile: an
      # :outputs hash that exists without :html makes that URL the raw .xml
      # out_path, so a partly filled hash must never be visible.
      def file_compile_formats(filename, identifier, opts, processor)
        f = {}
        format = opts[:extension_keys]
        concatenate_presentation?({ format: }) and format << :presentation
        format.each do |e|
          e == :pdf and output_filename = opts[:pdffile]
          file_compile_format(filename, identifier, e, f,
                              new_output_fname: output_filename,
                              processor: processor)
        end
        @files.set(identifier, :outputs, f)
      end

      # Generate output filename with correct extension
      def output_filename_with_extension(fname, format, processor)
        ext = Metanorma::Processor.extension_for(processor, format)
        fname_base = File.basename(fname)
        # ONLY replace .xml or .html extensions, NEVER remove section numbers
        if /\.(xml|html)$/.match?(fname_base)
          fname_base.sub(/\.(xml|html)$/, ".#{ext}")
        else
          "#{fname_base}.#{ext}"
        end
      end

      # Move file to new output filename if specified. A member that
      # failed to render has nothing to move: keep the original name
      # registered so output verification reports it as missing, rather
      # than crashing the whole collection on the mv (#586).
      def handle_new_output_filename(output_fname, new_output_fname)
        return output_fname unless new_output_fname

        src = File.join(@outdir, output_fname)
        File.exist?(src) or return output_fname
        FileUtils.mv(src, File.join(@outdir, new_output_fname))
        new_output_fname
      end

      # Apply custom filename pattern with substitutions
      def apply_custom_filename_pattern(ident, custom_fname, output_fname,
ext)
        idx = @files.get(ident, :idx)
        original_file = @files.get(ident, :ref)
        basename = File.basename(original_file, ".*")
        basename_legacy = File.basename(original_file)
        custom_fname = @files.substitute_filename_pattern(
          custom_fname, document_num: idx,
                        basename: basename, basename_legacy: basename_legacy
        )
        if File.dirname(custom_fname) == "."
          output_fname
        else
          preserve_output_dir_structure(custom_fname, output_fname, ext,
                                        explicit_custom: true)
        end
      end

      # Apply directory preservation for files with directory structure
      def apply_directory_preservation(fname, output_fname, ext)
        fname_dir = File.dirname(fname)
        output_fname = File.join(fname_dir, output_fname)
        preserve_output_dir_structure(fname, output_fname, ext)
      end

      # Compile single format for a file and update outputs hash; opts
      # carries the custom pdf filename (:new_output_fname) and the flavour
      # :processor resolving the format-to-extension mapping.
      def file_compile_format(fname, ident, format, outputs, opts)
        ext = Metanorma::Processor.extension_for(opts[:processor], format)
        output_fname = output_filename_with_extension(fname, format,
                                                      opts[:processor])
        output_fname = handle_new_output_filename(output_fname,
                                                  opts[:new_output_fname])
        if !opts[:new_output_fname] &&
            (custom = @files.preserve_directory_structure?(ident))
          output_fname = apply_custom_filename_pattern(ident, custom,
                                                       output_fname, ext)
        elsif !opts[:new_output_fname] && File.dirname(fname) != "."
          output_fname = apply_directory_preservation(fname, output_fname,
                                                      ext)
        end
        should_skip = /html$/.match?(ext) && @files.get(ident, :sectionsplit)
        should_skip or outputs[format] = File.join(@outdir, output_fname)
      end

      # Determine if file should be moved to subdirectory
      def should_move_to_subdirectory?(ext, output_basename, explicit_custom)
        ext = ext.to_s # a format with no known extension resolves to nil
        if explicit_custom
          # For explicit output-filename: move html, Word (doc/docx), pdf,
          # presentation.xml. Word output is .docx since the legacy .doc
          # converter was deleted (metanorma/metanorma#1545).
          ext.end_with?("html") || %w(doc docx pdf).include?(ext) ||
            output_basename.end_with?(".presentation.xml")
        else
          # Default: only HTML and presentation files
          ext.end_with?("html") ||
            output_basename.end_with?(".html", ".presentation.xml")
        end
      end

      # Move file from root to subdirectory
      def move_file_to_subdirectory(fname_dir, output_basename)
        output_with_dir = File.join(fname_dir, output_basename)
        output_dest = File.join(@outdir, output_with_dir)
        output_src = File.join(@outdir, output_basename)
        return nil unless File.exist?(output_src) && output_src != output_dest

        FileUtils.mkdir_p(File.dirname(output_dest))
        FileUtils.mv(output_src, output_dest)
        output_with_dir
      end

      # Handle case where destination already exists
      def handle_existing_destination(output_with_dir, output_src)
        output_dest = File.join(@outdir, output_with_dir)
        return nil unless File.exist?(output_dest)
        return output_with_dir unless File.exist?(output_src)

        FileUtils.rm_f(output_src)
        FileUtils.rm_f(output_src.sub(/\.html$/, ".diagnostics.json"))
        output_with_dir
      end

      # Generate custom basename with extension
      def custom_basename_with_extension(fname, output_basename)
        custom_basename = File.basename(fname, ".*")
        ext = File.extname(output_basename)
        "#{custom_basename}#{ext}"
      end

      # Preserve directory structure from input filename in output; ext is
      # the output extension string the caller resolved for its format.
      def preserve_output_dir_structure(fname, output_fname, ext = "",
explicit_custom: false)
        fname_dir = File.dirname(fname)
        return output_fname if fname_dir == "."

        output_basename = File.basename(output_fname)
        should_move = should_move_to_subdirectory?(ext, output_basename,
                                                   explicit_custom)
        if should_move
          result = move_file_to_subdirectory(fname_dir, output_basename)
          return result if result

          handle_existing_destination(File.join(fname_dir, output_basename),
                                      File.join(@outdir,
                                                output_basename)) || output_fname
        elsif explicit_custom
          custom_basename_with_extension(fname, output_basename)
        else
          output_basename
        end
      end

      def copy_file_to_dest(identifier)
        out = Pathname.new(@files.get(identifier, :out_path)).cleanpath
        out.absolute? and
          out = out.relative_path_from(File.expand_path(FileUtils.pwd))
        dest = File.join(@outdir,
                         @disambig.source2dest_filename(out.to_s,
                                                        preserve_dirs: true))
        FileUtils.mkdir_p(File.dirname(dest))
        source = @files.get(identifier, :ref)
        source != dest and FileUtils.cp_r source, dest, remove_destination: true
      end
    end
  end
end
