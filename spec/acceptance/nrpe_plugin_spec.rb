# frozen_string_literal: true

require 'spec_helper_acceptance'

nrpe_plugindir = case fact('osfamily')
                 when 'Debian' then '/usr/lib/nagios/plugins'
                 when 'FreeBSD' then '/usr/local/libexec/nagios'
                 else '/usr/lib64/nagios/plugins'
                 end

describe 'nrpe::plugin define' do
  before(:all) do
    nrpe_plugin_package = case fact('osfamily')
                          when 'Debian' then 'nagios-nrpe-plugin'
                          when 'FreeBSD' then 'nagios-plugins'
                          else 'nagios-plugins-nrpe'
                          end
    apply_manifest("package { '#{nrpe_plugin_package}': ensure => present }", catch_failures: true)
  end

  describe 'Scenario: plugin with content' do
    let(:pp) do
      <<~PUPPET
        include nrpe

        nrpe::plugin { 'check_acceptance':
          content => "#!/bin/sh\\necho 'OK - acceptance plugin'\\nexit 0\\n",
        }

        nrpe::command { 'check_acceptance':
          command => 'check_acceptance',
        }
      PUPPET
    end

    it_behaves_like 'an idempotent resource'

    describe file("#{nrpe_plugindir}/check_acceptance") do
      it { is_expected.to be_file }
      it { is_expected.to be_mode 755 }
      it { is_expected.to be_owned_by 'root' }
    end

    describe command("#{nrpe_plugindir}/check_nrpe -H 127.0.0.1 -c check_acceptance") do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.to match(%r{OK - acceptance plugin}) }
    end
  end

  describe 'Scenario: plugin with non-OK exit status' do
    let(:pp) do
      <<~PUPPET
        include nrpe

        nrpe::plugin { 'check_acceptance':
          content => "#!/bin/sh\\necho 'CRITICAL - acceptance plugin'\\nexit 2\\n",
        }

        nrpe::command { 'check_acceptance':
          command => 'check_acceptance',
        }
      PUPPET
    end

    it_behaves_like 'an idempotent resource'

    describe command("#{nrpe_plugindir}/check_nrpe -H 127.0.0.1 -c check_acceptance") do
      its(:exit_status) { is_expected.to eq 2 }
      its(:stdout) { is_expected.to match(%r{CRITICAL - acceptance plugin}) }
    end
  end

  describe 'Scenario: plugin and command absent' do
    let(:pp) do
      <<~PUPPET
        include nrpe

        nrpe::plugin { 'check_acceptance':
          ensure => absent,
        }

        nrpe::command { 'check_acceptance':
          ensure  => absent,
          command => 'check_acceptance',
        }
      PUPPET
    end

    it_behaves_like 'an idempotent resource'

    describe file("#{nrpe_plugindir}/check_acceptance") do
      it { is_expected.not_to exist }
    end

    describe command("#{nrpe_plugindir}/check_nrpe -H 127.0.0.1 -c check_acceptance") do
      its(:exit_status) { is_expected.not_to eq 0 }
      its(:stdout) { is_expected.to match(%r{not defined}) }
    end
  end
end
