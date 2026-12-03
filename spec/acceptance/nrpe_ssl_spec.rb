# frozen_string_literal: true

require 'spec_helper_acceptance'

nrpe_plugindir = case fact('osfamily')
                 when 'Debian' then '/usr/lib/nagios/plugins'
                 when 'FreeBSD' then '/usr/local/libexec/nagios'
                 else '/usr/lib64/nagios/plugins'
                 end
check_nrpe = "#{nrpe_plugindir}/check_nrpe -H 127.0.0.1 -c check_dummy -A /root/nrpe-pki/ca-cert.pem"
client_cert_args = '-C /root/nrpe-pki/client-cert.pem -K /root/nrpe-pki/client-key.pem'

describe 'nrpe class with ssl' do
  before(:all) do
    nrpe_plugin_package = case fact('osfamily')
                          when 'Debian' then 'nagios-nrpe-plugin'
                          when 'FreeBSD' then 'nagios-plugins'
                          else 'nagios-plugins-nrpe'
                          end
    apply_manifest("package { ['#{nrpe_plugin_package}', 'openssl']: ensure => present }", catch_failures: true)

    # Self-signed CA plus server and client certificates
    shell(<<~SHELL)
      set -e
      mkdir -p /root/nrpe-pki && cd /root/nrpe-pki
      openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=NRPE Acceptance CA' -keyout ca-key.pem -out ca-cert.pem
      for name in server client; do
        openssl req -newkey rsa:2048 -nodes -subj "/CN=nrpe-${name}" -keyout "${name}-key.pem" -out "${name}.csr"
        openssl x509 -req -days 1 -in "${name}.csr" -CA ca-cert.pem -CAkey ca-key.pem -CAcreateserial -out "${name}-cert.pem"
      done
    SHELL
  end

  let(:ssl_client_certs) { 'ask' }
  let(:pp) do
    <<~PUPPET
      class { 'nrpe':
        ssl_cacert_file_content     => file('/root/nrpe-pki/ca-cert.pem'),
        ssl_cert_file_content       => file('/root/nrpe-pki/server-cert.pem'),
        ssl_privatekey_file_content => file('/root/nrpe-pki/server-key.pem'),
        ssl_client_certs            => '#{ssl_client_certs}',
      }

      nrpe::command { 'check_dummy':
        command => 'check_dummy 0',
      }
    PUPPET
  end

  describe 'Scenario: ssl_client_certs ask' do
    it_behaves_like 'an idempotent resource'

    describe file('/etc/nagios/nrpe.cfg') do
      its(:content) { is_expected.to match(%r{^ssl_cert_file=/etc/nagios/nrpe-ssl/nrpe-cert\.pem$}) }
      its(:content) { is_expected.to match(%r{^ssl_client_certs=1$}) }
    end

    describe file('/etc/nagios/nrpe-ssl/nrpe-key.pem') do
      it { is_expected.to be_mode 640 }
      it { is_expected.to be_owned_by 'root' }
    end

    describe command('echo | openssl s_client -connect 127.0.0.1:5666 -CAfile /root/nrpe-pki/ca-cert.pem 2>&1') do
      its(:stdout) { is_expected.to match(%r{CN\s*=\s*nrpe-server}) }
      its(:stdout) { is_expected.to match(%r{Verify return code: 0 \(ok\)}) }
    end

    describe command(check_nrpe) do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.to match('OK') }
    end
  end

  describe 'Scenario: ssl_client_certs require' do
    let(:ssl_client_certs) { 'require' }

    it_behaves_like 'an idempotent resource'

    describe file('/etc/nagios/nrpe.cfg') do
      its(:content) { is_expected.to match(%r{^ssl_client_certs=2$}) }
    end

    describe command(check_nrpe) do
      its(:exit_status) { is_expected.not_to eq 0 }
    end

    describe command("#{check_nrpe} #{client_cert_args}") do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.to match('OK') }
    end
  end
end
