require "test_helper"

class GithubRepoTest < ActiveSupport::TestCase
  test "parses the ways people paste a repo link" do
    {
      "https://github.com/hackclub/auth" => "hackclub/auth",
      "  github.com/hackclub/auth.git " => "hackclub/auth",
      "http://www.github.com/rails/rails/" => "rails/rails",
      "https://GitHub.com/a-b/c.d_e" => "a-b/c.d_e"
    }.each { |url, slug| assert_equal slug, GithubRepo.parse(url)&.slug, url }
  end

  test "rejects anything that isn't exactly a github.com repo" do
    [
      nil, "", "hackclub/auth", "https://github.com/hackclub",
      "https://github.com/hackclub/auth/issues", "https://github.com/hackclub/auth?tab=readme",
      "https://github.com/-bad/repo", "https://github.com/bad-/repo", "https://github.com/a--b/repo",
      "https://github.com/a/..", "https://github.com/a/.",
      "https://evil.example/github.com/a/b", "https://github.com.evil.example/a/b",
      "https://github.com@evil.example/a/b", "javascript:alert(1)//github.com/a/b",
      "https://github.com/a/b\nhttps://evil.example"
    ].each { |url| assert_nil GithubRepo.parse(url), url.inspect }
  end

  test "only ever asks the GitHub API about the parsed owner and repo" do
    stub_github(:public) do |requested|
      assert GithubRepo.parse("github.com/hackclub/auth.git").exists?
      assert_equal [ "https://api.github.com/repos/hackclub/auth" ], requested
    end
  end

  test "missing or private repos don't exist; outages raise" do
    stub_github(:missing) { assert_not GithubRepo.new("a", "b").exists? }
    stub_github(:down) { assert_raises(GithubRepo::Unavailable) { GithubRepo.new("a", "b").exists? } }
  end
end
