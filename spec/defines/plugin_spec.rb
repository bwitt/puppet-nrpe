# frozen_string_literal: true

require 'spec_helper'

describe 'nrpe::plugin' do
  on_supported_os.each do |os, facts|
    context "on #{os}" do
      let :facts do
        facts
      end

      let(:title) { 'check_users' }
      let(:params) do
        {
          ensure: 'present',
          source: 'puppet:///modules/profile/nrpe/check_users',
        }
      end

      let(:files_group) { (facts[:os]['family'] == 'FreeBSD') ? 'wheel' : 'root' }
      let(:libdir) do
        case facts[:os]['family']
        when 'FreeBSD' then '/usr/local/libexec/nagios'
        when 'Debian' then '/usr/lib/nagios/plugins'
        else '/usr/lib64/nagios/plugins'
        end
      end

      it { is_expected.to compile.with_all_deps }

      case facts[:os]['family']
      when 'Debian'
        it { is_expected.to contain_file('/usr/lib/nagios/plugins/check_users').that_requires('Package[nagios-nrpe-server]') }
      when 'Gentoo'
        it { is_expected.to contain_file('/usr/lib/nagios/plugins/check_users').that_requires('Package[net-analyzer/nrpe]') }
      when 'FreeBSD'
        it { is_expected.to contain_file('/usr/local/libexec/nagios/check_users').that_requires('Package[nrpe]') }
      else
        it { is_expected.to contain_file('/usr/lib64/nagios/plugins/check_users').that_requires('Package[nrpe]') }
      end

      it do
        is_expected.to contain_file("#{libdir}/check_users").with(
          ensure: 'present',
          source: 'puppet:///modules/profile/nrpe/check_users',
          owner: 'root',
          group: files_group,
          mode: '0755',
        )
      end

      context 'with content' do
        let(:params) { { content: "#!/bin/sh\necho OK\n" } }

        it { is_expected.to contain_file("#{libdir}/check_users").with_content("#!/bin/sh\necho OK\n").without_source }
      end

      context 'with both content and source' do
        let(:params) { { content: 'foo', source: 'puppet:///modules/profile/nrpe/check_users' } }

        it { is_expected.to compile.and_raise_error(%r{Use one of `content` or `source`, not both}) }
      end

      context 'with neither content nor source' do
        let(:params) { {} }

        it { is_expected.to compile.and_raise_error(%r{One of `content` or `source` should be specified}) }
      end

      context 'with ensure absent and no content or source' do
        let(:params) { { ensure: 'absent' } }

        it { is_expected.to contain_file("#{libdir}/check_users").with_ensure('absent') }
      end
    end
  end
end
