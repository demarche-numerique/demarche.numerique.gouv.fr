# frozen_string_literal: true

RSpec.describe Ethon::Easy do
  describe '#reset' do
    it 'forgets a CURLOPT_RESOLVE pin that no transfer has loaded' do
      easy = described_class.new
      pin = FFI::AutoPointer.new(
        Ethon::Curl.slist_append(nil, 'pinned.invalid:9:127.0.0.1'),
        Ethon::Curl.method(:slist_free_all)
      )
      easy.http_request('http://pinned.invalid:9/', :get, resolve: pin)
      easy.reset

      easy.http_request('http://pinned.invalid:9/', :get)
      easy.perform

      expect(easy.return_code).to eq(:couldnt_resolve_host)
    end
  end
end
