module ProjectsHelper
  # The project's cover (resized), or a graph-paper placeholder with its
  # initial when it doesn't have one yet.
  def project_cover(project, variant: :card, **options)
    classes = class_names("project-cover", options.delete(:class))

    if project.cover_image.attached? && project.cover_image.blob.persisted?
      image_tag project.cover_image.variant(variant), alt: "", class: classes, loading: "lazy", decoding: "async", **options
    else
      tag.div(class: class_names(classes, "project-cover--empty"), aria: { hidden: true }) do
        tag.span(project.name.to_s.first&.upcase || "?", class: "project-cover__initial")
      end
    end
  end

  # "hackclub/auth" for display.
  def project_repo_slug(project) = project.repo&.slug || project.repo_url

  # Opens user-supplied links in a new tab without handing them our window.
  def external_link_to(name = nil, url = nil, **options, &block)
    options = { target: "_blank", rel: "noopener noreferrer nofollow ugc", **options }
    block ? link_to(name, options, &block) : link_to(name, url, options)
  end

  # aria-invalid/aria-describedby for a form field, pointing at its error.
  def field_aria(record, attribute)
    return {} if record.errors[attribute].none?

    { aria: { invalid: true, describedby: "#{record.model_name.param_key}_#{attribute}_error" } }
  end
end
