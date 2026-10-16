module LegalHelper
  # Collects one numbered section of a legal document. Called from the
  # legal/_terms and legal/_privacy partials; legal/show then renders the
  # contents box and the sections from what was collected.
  def legal_section(title, &block)
    legal_sections << { title: title, id: title.parameterize, body: capture(&block) }
    nil
  end

  def legal_sections
    @legal_sections ||= []
  end
end
