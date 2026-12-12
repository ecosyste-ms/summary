require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  def package(id)
    { 'id' => id, 'ecosystem' => 'npm', 'name' => "package-#{id}" }
  end

  def stub_packages_page(project, page, body, next_page: nil, status: 200)
    headers = { 'Content-Type' => 'application/json' }
    if next_page
      headers['Link'] = %(<https://packages.ecosyste.ms/api/v1/packages/lookup?repository_url=#{project.url}&page=#{next_page}>; rel="next")
    end
    stub_request(:get, 'https://packages.ecosyste.ms/api/v1/packages/lookup')
      .with(query: { repository_url: project.url, page: page.to_s })
      .to_return(status: status, body: body.to_json, headers: headers)
  end

  test 'fetch_packages combines and deduplicates every page before saving' do
    project = Project.create!(url: 'https://github.com/example/paged')
    first = stub_packages_page(project, 1, [package(1), package(2)], next_page: 2)
    second = stub_packages_page(project, 2, [package(2), package(3)])

    project.fetch_packages

    assert_equal [1, 2, 3], project.reload.packages.map { |entry| entry['id'] }
    assert_requested first, times: 1
    assert_requested second, times: 1
  end

  test 'fetch_packages preserves the existing list when a later page fails' do
    existing = [package(9)]
    project = Project.create!(url: 'https://github.com/example/failing', packages: existing)
    stub_packages_page(project, 1, [package(1)], next_page: 2)
    failing = stub_packages_page(project, 2, { error: 'unavailable' }, status: 500)

    project.fetch_packages

    assert_equal existing, project.reload.packages
    assert_requested failing, times: 1
  end
end
